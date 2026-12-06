"""Anh dai dien: nguoi dung tu tai len (cat vuong 512px, bo EXIF), SV lay tu anh dang ky khuon
mat con cho duyet (ban sao rieng), xoa; khong bi don anh qua han; xoa theo tai khoan."""
import json
import os
import time

import cv2
import numpy as np

from app.core.config import settings
from app.db import models
from app.services.evidence_cleanup import cleanup_expired_evidence
from tests.conftest import auth_headers, login


def _jpeg(width=800, height=600, color=(40, 90, 200)) -> bytes:
    img = np.zeros((height, width, 3), dtype=np.uint8)
    img[:] = color
    return cv2.imencode(".jpg", img)[1].tobytes()


def _evidence(tmp_path, monkeypatch):
    monkeypatch.setattr(settings, "EVIDENCE_DIR", str(tmp_path))
    return tmp_path


def _file_of(url: str, base) -> str:
    return os.path.join(str(base), url.split("?")[0][len("/evidence/"):])


def _upload(client, headers, data: bytes, name="anh.jpg"):
    return client.post("/auth/me/avatar", headers=headers, files={"image": (name, data, "image/jpeg")})


def test_upload_avatar_square_512_and_shown_everywhere(client, seed, tmp_path, monkeypatch):
    base = _evidence(tmp_path, monkeypatch)
    sv = auth_headers(login(client, "sv1@test.local", "sv123"))
    resp = _upload(client, sv, _jpeg(1600, 900))
    assert resp.status_code == 200, resp.text
    url = resp.json()["avatar_url"]
    assert url.startswith("/evidence/avatars/") and "sig=" in url

    saved = cv2.imread(_file_of(url, base))
    assert saved.shape[:2] == (512, 512)  # cat vuong giua, thu nho
    assert client.get(url).status_code == 200  # tai qua URL co chu ky

    assert "sig=" in client.get("/auth/me", headers=sv).json()["avatar_url"]
    assert "sig=" in client.get("/students/me/profile", headers=sv).json()["avatar_url"]


def test_small_image_kept_size_and_non_image_rejected(client, seed, tmp_path, monkeypatch):
    base = _evidence(tmp_path, monkeypatch)
    gv = auth_headers(login(client, "gv1@test.local", "gv123"))
    url = _upload(client, gv, _jpeg(300, 200)).json()["avatar_url"]
    assert cv2.imread(_file_of(url, base)).shape[:2] == (200, 200)
    assert "sig=" in client.get("/lecturers/me", headers=gv).json()["avatar_url"]

    assert _upload(client, gv, b"khong phai anh").status_code == 400
    assert _upload(client, gv, b"0" * (5 * 1024 * 1024 + 1)).status_code == 413


def test_replace_deletes_old_file_and_delete_clears(client, seed, tmp_path, monkeypatch):
    base = _evidence(tmp_path, monkeypatch)
    admin = auth_headers(login(client, "admin@test.local", "admin123"))
    first = _file_of(_upload(client, admin, _jpeg()).json()["avatar_url"], base)
    second = _file_of(_upload(client, admin, _jpeg(color=(0, 200, 0))).json()["avatar_url"], base)
    assert not os.path.exists(first) and os.path.exists(second)

    assert client.delete("/auth/me/avatar", headers=admin).json() == {"avatar_url": None}
    assert not os.path.exists(second)
    assert client.get("/auth/me", headers=admin).json()["avatar_url"] is None


def test_student_takes_pending_face_photo_as_separate_copy(client, db_session, seed, tmp_path, monkeypatch):
    base = _evidence(tmp_path, monkeypatch)
    sv = auth_headers(login(client, "sv1@test.local", "sv123"))
    assert client.get("/students/me/profile", headers=sv).json()["face_photo_available"] is False
    assert client.post("/auth/me/avatar/from-face", headers=sv).status_code == 409

    # Anh mat cat de can bo duyet (face_service._save_review_crop luu o faces/<sv>/).
    os.makedirs(base / "faces" / str(seed["sv1_id"]))
    crop = base / "faces" / str(seed["sv1_id"]) / "cho-duyet.jpg"
    crop.write_bytes(_jpeg(240, 300))
    db_session.add(models.FaceEmbedding(student_id=seed["sv1_id"], embedding=np.ones(512).tolist(),
                                        status="pending", source_image=f"/evidence/faces/{seed['sv1_id']}/cho-duyet.jpg"))
    db_session.commit()

    assert client.get("/students/me/profile", headers=sv).json()["face_photo_available"] is True
    resp = client.post("/auth/me/avatar/from-face", headers=sv)
    assert resp.status_code == 200, resp.text
    avatar_file = _file_of(resp.json()["avatar_url"], base)
    assert os.path.exists(avatar_file) and "avatars" in avatar_file

    # Duyet xong anh doi chieu bi xoa nhu cu; anh dai dien la ban rieng nen con.
    crop.unlink()
    assert os.path.exists(avatar_file)
    # Can bo xem ho so: khong lo co "con anh khuon mat".
    admin = auth_headers(login(client, "admin@test.local", "admin123"))
    assert client.get(f"/students/{seed['sv1_id']}/profile", headers=admin).json()["face_photo_available"] is False


def test_face_photo_prefers_front_pose_of_latest_registration(client, db_session, seed, tmp_path, monkeypatch):
    base = _evidence(tmp_path, monkeypatch)
    sv = auth_headers(login(client, "sv1@test.local", "sv123"))
    folder = base / "faces" / str(seed["sv1_id"])
    os.makedirs(folder)
    colors = {"front": (0, 0, 250), "left": (0, 250, 0), "right": (250, 0, 0)}  # BGR
    for pose, color in colors.items():
        (folder / f"{pose}.jpg").write_bytes(_jpeg(300, 300, color))
        db_session.add(models.FaceEmbedding(student_id=seed["sv1_id"], embedding=np.ones(512).tolist(),
                                            status="pending", batch_id="a" * 32, pose=pose,
                                            source_image=f"/evidence/faces/{seed['sv1_id']}/{pose}.jpg"))
        db_session.flush()
    db_session.commit()
    url = client.post("/auth/me/avatar/from-face", headers=sv).json()["avatar_url"]
    blue, green, red = cv2.imread(_file_of(url, base))[150, 150]
    assert red > 200 and green < 60 and blue < 60  # anh chup thang, khong phai anh nghieng moi nhat


def test_only_students_take_face_photo(client, seed, tmp_path, monkeypatch):
    _evidence(tmp_path, monkeypatch)
    gv = auth_headers(login(client, "gv1@test.local", "gv123"))
    assert client.post("/auth/me/avatar/from-face", headers=gv).status_code == 403


def test_cleanup_keeps_avatars(client, db_session, seed, tmp_path, monkeypatch):
    base = _evidence(tmp_path, monkeypatch)
    sv = auth_headers(login(client, "sv1@test.local", "sv123"))
    avatar_file = _file_of(_upload(client, sv, _jpeg()).json()["avatar_url"], base)
    os.makedirs(base / "5")
    old_evidence = base / "5" / "cu.jpg"
    old_evidence.write_bytes(b"x")
    old = time.time() - (settings.EVIDENCE_RETENTION_DAYS + 5) * 86400
    for path in (avatar_file, old_evidence):
        os.utime(path, (old, old))

    assert cleanup_expired_evidence(db_session) == 1
    assert not old_evidence.exists()
    assert os.path.exists(avatar_file)


def test_deleting_account_removes_avatar_and_audit_hides_path(client, db_session, seed, tmp_path, monkeypatch):
    base = _evidence(tmp_path, monkeypatch)
    sv2 = auth_headers(login(client, "sv2@test.local", "sv123"))
    avatar_file = _file_of(_upload(client, sv2, _jpeg()).json()["avatar_url"], base)

    entry = (db_session.query(models.AuditLog).filter_by(target_type="user")
             .order_by(models.AuditLog.id.desc()).first())
    assert json.loads(entry.detail)["avatar"] == "(đã thay đổi)"

    admin = auth_headers(login(client, "admin@test.local", "admin123"))
    assert client.delete(f"/students/{seed['sv2_id']}", headers=admin).status_code == 200
    assert not os.path.exists(avatar_file)
