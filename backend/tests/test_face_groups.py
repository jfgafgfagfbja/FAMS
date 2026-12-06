"""3 anh cua mot lan dang ky khuon mat la mot ho so: gom theo batch_id (ban cu theo thoi gian),
can bo duyet/tu choi ca ho so mot lan (PATCH /faces/decide)."""
import os
import uuid
from datetime import datetime, timedelta

import cv2
import numpy as np
import pytest

from app.core.config import settings
from app.db import models
from app.services import antispoof_service, face_service
from tests.conftest import auth_headers, consent_body, login


class _FakeFace:
    def __init__(self, embedding):
        self.bbox = np.array([20, 20, 180, 180], dtype=np.float32)
        self.normed_embedding = embedding


@pytest.fixture()
def engine(monkeypatch, tmp_path):
    """Bo qua nhan dien/chat luong/chong gia mao that; moi anh cho mot embedding khac nhau."""
    monkeypatch.setattr(settings, "EVIDENCE_DIR", str(tmp_path))
    counter = iter(range(1000))

    def fake_get(_img):
        emb = np.random.RandomState(next(counter)).rand(512).astype(np.float32)
        return [_FakeFace(emb / np.linalg.norm(emb))]

    monkeypatch.setattr(face_service, "get_engine", lambda: type("E", (), {"get": staticmethod(fake_get)})())
    monkeypatch.setattr(face_service, "_check_quality", lambda img, face: None)
    monkeypatch.setattr(antispoof_service, "check_liveness", lambda img, bbox: (True, 0.95))
    return tmp_path


def _jpeg():
    return cv2.imencode(".jpg", np.full((200, 200, 3), 120, dtype=np.uint8))[1].tobytes()


def _student(client, seed, who="sv1"):
    headers = auth_headers(login(client, f"{who}@test.local", "sv123"))
    client.post(f"/students/{seed[f'{who}_id']}/consent", json=consent_body(), headers=headers)
    return headers


def _enroll(client, headers, student_id, pose, batch=None):
    data = {"batch": batch} if batch else None
    return client.post(f"/faces/enroll/{student_id}", headers=headers, data=data,
                       files={"images": (f"{pose}.jpg", _jpeg(), "image/jpeg")})


def _admin(client):
    return auth_headers(login(client, "admin@test.local", "admin123"))


def test_three_poses_with_same_batch_are_one_group(client, seed, engine):
    sv = _student(client, seed)
    batch = uuid.uuid4().hex
    for pose in ("front", "left", "right"):
        assert _enroll(client, sv, seed["sv1_id"], pose, batch).json()["ok"] is True

    pending = client.get("/faces/pending", headers=_admin(client)).json()
    assert len(pending) == 3
    assert len({p["group_key"] for p in pending}) == 1
    assert [p["pose"] for p in pending] == ["front", "left", "right"]
    mine = client.get("/faces/mine", headers=sv).json()
    assert {m["group_key"] for m in mine} == {pending[0]["group_key"]}


def test_calls_without_batch_are_separate_groups(client, seed, engine):
    sv = _student(client, seed)
    _enroll(client, sv, seed["sv1_id"], "front")
    _enroll(client, sv, seed["sv1_id"], "anh_bat_ky")
    pending = client.get("/faces/pending", headers=_admin(client)).json()
    assert len({p["group_key"] for p in pending}) == 2
    assert pending[1]["pose"] == ""  # ten tep khong phai tu the
    assert _enroll(client, sv, seed["sv1_id"], "front", "khong-hop-le").status_code == 422


def test_old_records_grouped_by_time_never_across_students(client, db_session, seed):
    start = datetime(2026, 9, 4, 6, 18)
    for student, minutes in [("sv1_id", 0), ("sv1_id", 1), ("sv1_id", 2), ("sv2_id", 1), ("sv1_id", 40)]:
        db_session.add(models.FaceEmbedding(student_id=seed[student], embedding=np.ones(512).tolist(),
                                            status="pending", created_at=start + timedelta(minutes=minutes)))
    db_session.commit()
    pending = client.get("/faces/pending", headers=_admin(client)).json()
    sizes = {}
    for p in pending:
        sizes.setdefault((p["student_id"], p["group_key"]), 0)
        sizes[(p["student_id"], p["group_key"])] += 1
    assert sorted(sizes.values()) == [1, 1, 3]
    assert len({key for _sid, key in sizes}) == 3


def test_decide_whole_group_at_once(client, db_session, seed, engine):
    sv = _student(client, seed)
    batch = uuid.uuid4().hex
    for pose in ("front", "left", "right"):
        _enroll(client, sv, seed["sv1_id"], pose, batch)
    admin = _admin(client)
    ids = [p["id"] for p in client.get("/faces/pending", headers=admin).json()]
    files = [os.path.join(str(engine), e.source_image[len("/evidence/"):])
             for e in db_session.query(models.FaceEmbedding).all()]
    assert all(os.path.exists(f) for f in files)

    assert client.patch("/faces/decide", json={"ids": ids, "approve": False, "reason": "  "}, headers=admin).status_code == 400
    resp = client.patch("/faces/decide", json={"ids": ids, "approve": True}, headers=admin)
    assert resp.status_code == 200, resp.text
    assert resp.json()["count"] == 3
    assert client.get("/faces/pending", headers=admin).json() == []
    assert not any(os.path.exists(f) for f in files)  # anh doi chieu bi xoa sau khi duyet
    assert client.get("/auth/me", headers=sv).json()["face_status"] == "approved"


def test_decide_is_all_or_nothing(client, db_session, seed):
    embs = [models.FaceEmbedding(student_id=seed[s], embedding=np.ones(512).tolist(), status=st)
            for s, st in [("sv1_id", "pending"), ("sv1_id", "approved"), ("sv2_id", "pending")]]
    db_session.add_all(embs)
    db_session.commit()
    a, approved, other = (e.id for e in embs)
    admin = _admin(client)
    body = {"approve": False, "reason": "Anh mo"}
    assert client.patch("/faces/decide", json={"ids": [a, approved], **body}, headers=admin).status_code == 409
    assert client.patch("/faces/decide", json={"ids": [a, other], **body}, headers=admin).status_code == 400
    assert client.patch("/faces/decide", json={"ids": [a, 999999], **body}, headers=admin).status_code == 404
    assert client.patch("/faces/decide", json={"ids": [], **body}, headers=admin).status_code == 422
    db_session.expire_all()
    assert db_session.get(models.FaceEmbedding, a).status == "pending"

    gv = auth_headers(login(client, "gv1@test.local", "gv123"))
    assert client.patch("/faces/decide", json={"ids": [a], **body}, headers=gv).status_code == 403

    assert client.patch("/faces/decide", json={"ids": [a], **body}, headers=admin).status_code == 200
    db_session.expire_all()
    emb = db_session.get(models.FaceEmbedding, a)
    assert (emb.status, emb.reject_reason) == ("rejected", "Anh mo")
