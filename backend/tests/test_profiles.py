"""Ho so ca nhan: SV (hoc van + lien lac + phu huynh lien ket), GV (cong tac + lien lac).

Can bo nhap/sua toan bo (SV: admin + P.CTSV; GV: admin + P.Dao tao); nguoi dung chi tu sua
phan lien lac. GV khong xem duoc ho so ca nhan cua SV. Nhat ky khong chep gia tri ca nhan.
"""
import json
from datetime import date, timedelta

from app.core.security import hash_password
from app.db import models
from tests.conftest import auth_headers, login
from tests.test_unit_roles import org  # noqa: F401 - fixture dung chung (P.CTSV, P.DT, Khoa)

FULL_STUDENT_PROFILE = {
    "gender": "male",
    "date_of_birth": "2005-02-21",
    "place_of_birth": "Quảng Trị",
    "class_name": "23CT4",
    "enrolled_on": "2023-09-03",
    "study_status": "studying",
    "education_level": "Đại học",
    "training_type": "Chính quy",
    "phone": "0905 123 456",
    "contact_address": "12 Nguyễn Văn Linh, Đà Nẵng",
}


def _h(client, email, password):
    return auth_headers(login(client, email, password))


def _sv1(client):
    return _h(client, "sv1@test.local", "sv123")


def _ctsv(client):
    return _h(client, "ctsv@test.local", "staff123")


def _gv1_id(db_session):
    return db_session.query(models.Lecturer).filter_by(lecturer_code="GV01").one().id


# ---------------------------------------------------------------- sinh vien

def test_new_student_profile_is_empty(client, seed):
    profile = client.get("/students/me/profile", headers=_sv1(client)).json()
    assert profile["student_code"] == "SV0001"
    assert profile["gender"] is None
    assert profile["date_of_birth"] is None
    assert profile["phone"] == ""
    assert profile["study_status"] == "studying"
    assert profile["parents"] == []


def test_affairs_fills_profile_and_student_sees_it(client, seed, org):
    resp = client.patch(f"/students/{seed['sv1_id']}", json=FULL_STUDENT_PROFILE, headers=_ctsv(client))
    assert resp.status_code == 200, resp.text

    profile = client.get("/students/me/profile", headers=_sv1(client)).json()
    for key, value in FULL_STUDENT_PROFILE.items():
        assert profile[key] == value, key

    me = client.get("/auth/me", headers=_sv1(client)).json()
    assert me["class_name"] == "23CT4"
    assert me["gender"] == "male"
    assert me["education_level"] == "Đại học"

    staff_view = client.get(f"/students/{seed['sv1_id']}/profile", headers=_ctsv(client)).json()
    assert staff_view["contact_address"] == FULL_STUDENT_PROFILE["contact_address"]


def test_student_only_edits_own_contact(client, seed):
    headers = _sv1(client)
    resp = client.patch("/students/me/contact", json={"phone": "0911222333", "contact_address": "KTX Đại học Kiến trúc"},
                        headers=headers)
    assert resp.status_code == 200, resp.text
    assert resp.json()["phone"] == "0911222333"

    # Truong ngoai lien lac: bi tu choi, khong lang le bo qua.
    assert client.patch("/students/me/contact", json={"class_name": "99XX"}, headers=headers).status_code == 422
    # Khong tu sua ho so qua endpoint cua can bo.
    assert client.patch(f"/students/{seed['sv1_id']}", json={"class_name": "99XX"}, headers=headers).status_code == 403
    assert client.get("/students/me/profile", headers=headers).json()["class_name"] == ""


def test_lecturer_cannot_read_student_profile(client, seed):
    gv = _h(client, "gv1@test.local", "gv123")
    assert client.get(f"/students/{seed['sv1_id']}", headers=gv).status_code == 200  # van diem danh duoc
    assert client.get(f"/students/{seed['sv1_id']}/profile", headers=gv).status_code == 403
    assert client.get("/students/me/profile", headers=gv).status_code == 403


def test_faculty_sees_only_own_faculty_profiles(client, seed, org):
    kt = _h(client, "khoa.kt@test.local", "staff123")
    assert client.get(f"/students/{seed['sv2_id']}/profile", headers=kt).status_code == 200
    assert client.get(f"/students/{seed['sv1_id']}/profile", headers=kt).status_code in (403, 404)


def test_linked_parents_listed_as_family(client, db_session, seed):
    user = models.User(email="me.sv1@test.local", password_hash=hash_password("ph123456"),
                       role="parent", full_name="Nguyễn Thị Mẹ")
    db_session.add(user)
    db_session.flush()
    parent = models.Parent(user_id=user.id, phone="0905000111")
    db_session.add(parent)
    db_session.flush()
    db_session.add(models.ParentStudent(parent_id=parent.id, student_id=seed["sv1_id"]))
    db_session.commit()

    parents = client.get("/students/me/profile", headers=_sv1(client)).json()["parents"]
    assert parents == [{"full_name": "Nguyễn Thị Mẹ", "email": "me.sv1@test.local", "phone": "0905000111"}]


def test_audit_log_records_change_but_not_personal_values(client, db_session, seed, org):
    client.patch(f"/students/{seed['sv1_id']}", json={"phone": "0905123456", "date_of_birth": "2005-02-21",
                                                      "class_name": "23CT4"}, headers=_ctsv(client))
    entry = (db_session.query(models.AuditLog).filter_by(target_type="student", target_id=seed["sv1_id"])
             .order_by(models.AuditLog.id.desc()).first())
    detail = json.loads(entry.detail)
    assert detail["phone"] == "(đã thay đổi)"
    assert detail["date_of_birth"] == "(đã thay đổi)"
    assert detail["class_name"] == ["", "23CT4"]  # truong khong ca nhan van ghi gia tri
    assert "0905123456" not in entry.detail
    assert "2005" not in entry.detail


def test_profile_validation(client, seed, org):
    headers = _ctsv(client)
    url = f"/students/{seed['sv1_id']}"
    tomorrow = (date.today() + timedelta(days=1)).isoformat()
    for bad in ({"phone": "abc"}, {"phone": "1234567"}, {"phone": "0" * 16}, {"date_of_birth": tomorrow},
                {"date_of_birth": "1899-12-31"}, {"gender": "x"}, {"study_status": "dang-hoc"},
                {"class_name": "x" * 31}):
        assert client.patch(url, json=bad, headers=headers).status_code == 422, bad
    assert client.patch(url, json={"phone": "+84 905-123.456"}, headers=headers).status_code == 200


def test_null_clears_text_field_instead_of_failing(client, seed, org):
    headers = _ctsv(client)
    url = f"/students/{seed['sv1_id']}"
    client.patch(url, json={"place_of_birth": "Huế", "study_status": "reserved"}, headers=headers)
    resp = client.patch(url, json={"place_of_birth": None, "study_status": None, "gender": None}, headers=headers)
    assert resp.status_code == 200, resp.text
    profile = client.get(f"{url}/profile", headers=headers).json()
    assert profile["place_of_birth"] == ""
    assert profile["study_status"] == "reserved"  # null khong xoa trang thai hoc


# ---------------------------------------------------------------- giang vien

def test_lecturer_profile_contact_and_academic_fields(client, db_session, seed, org):
    gv = _h(client, "gv1@test.local", "gv123")
    profile = client.get("/lecturers/me", headers=gv).json()
    assert profile["lecturer_code"] == "GV01"
    assert profile["degree"] == ""
    assert profile["phone"] == ""

    resp = client.patch("/lecturers/me/contact", json={"phone": "0236 3888 999", "office": "Phòng 304 nhà A"}, headers=gv)
    assert resp.status_code == 200, resp.text
    assert resp.json()["office"] == "Phòng 304 nhà A"
    # Hoc ham/hoc vi do P.Dao tao nhap, GV khong tu sua.
    assert client.patch("/lecturers/me/contact", json={"degree": "TS"}, headers=gv).status_code == 422

    gv1_id = _gv1_id(db_session)
    pdt = _h(client, "pdt@test.local", "staff123")
    resp = client.patch(f"/lecturers/{gv1_id}",
                        json={"gender": "female", "academic_rank": "PGS", "degree": "TS", "position": "Trưởng bộ môn"},
                        headers=pdt)
    assert resp.status_code == 200, resp.text
    assert client.patch(f"/lecturers/{gv1_id}", json={"degree": "Tiến sĩ"}, headers=pdt).status_code == 422

    full = client.get(f"/lecturers/{gv1_id}", headers=pdt).json()
    assert (full["academic_rank"], full["degree"], full["position"], full["phone"]) == ("PGS", "TS", "Trưởng bộ môn", "0236 3888 999")
    me = client.get("/auth/me", headers=gv).json()
    assert (me["academic_rank"], me["degree"], me["gender"]) == ("PGS", "TS", "female")


def test_lecturer_profile_access(client, db_session, seed, org):
    gv1_id = _gv1_id(db_session)
    db_session.get(models.Lecturer, gv1_id).faculty_id = org["cntt_id"]
    db_session.commit()

    assert client.get("/lecturers/me", headers=_sv1(client)).status_code == 403
    assert client.get(f"/lecturers/{gv1_id}", headers=_sv1(client)).status_code == 403
    assert client.get(f"/lecturers/{gv1_id}", headers=_h(client, "khoa.cntt@test.local", "staff123")).status_code == 200
    # Can bo Khoa khac: cung pham vi voi danh sach giang vien.
    assert client.get(f"/lecturers/{gv1_id}", headers=_h(client, "khoa.kt@test.local", "staff123")).status_code == 404
    # P.CTSV khong quan ly giang vien.
    assert client.patch(f"/lecturers/{gv1_id}", json={"degree": "TS"}, headers=_ctsv(client)).status_code == 403
