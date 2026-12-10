"""Test nhap mot loat sinh vien tu tep Excel/CSV: POST /students/import, GET /students/import-template."""
import io

from openpyxl import Workbook, load_workbook

from app.db import models
from tests.conftest import auth_headers, login

XLSX = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"


def _xlsx(rows: list[list[object]]) -> bytes:
    book = Workbook()
    for row in rows:
        book.active.append(row)
    out = io.BytesIO()
    book.save(out)
    return out.getvalue()


def _import(client, token, content: bytes, *, filename="ds.xlsx", password="matkhau123", dry_run=True):
    return client.post(
        "/students/import",
        files={"file": (filename, content, XLSX if filename.endswith(".xlsx") else "text/csv")},
        data={"default_password": password, "dry_run": str(dry_run).lower()},
        headers=auth_headers(token),
    )


def _faculty(db_session) -> models.Unit:
    unit = models.Unit(code="CNTT", name="Khoa Công nghệ thông tin", type=models.UNIT_FACULTY)
    db_session.add(unit)
    db_session.flush()
    return unit


HEADER = ["MSSV", "Họ tên", "Email", "Ngành", "Năm nhập học", "Khoa", "Mật khẩu"]


def test_template_has_header_row_for_admin(client, seed):
    token = login(client, "admin@test.local", "admin123")
    resp = client.get("/students/import-template", headers=auth_headers(token))
    assert resp.status_code == 200
    sheet = load_workbook(io.BytesIO(resp.content)).worksheets[0]
    assert [c.value for c in sheet[1]] == HEADER


def test_dry_run_checks_without_creating(client, seed, db_session):
    _faculty(db_session)
    token = login(client, "admin@test.local", "admin123")
    content = _xlsx([HEADER,
                     ["SV1001", "Nguyễn Văn An", "an@example.com", "CNTT", 2023, "Khoa Công nghệ thông tin", ""],
                     ["SV1002", "Trần Thị Bình", "binh@example.com", "", "K2024", "cntt", "riengtu99"]])
    resp = _import(client, token, content, dry_run=True)
    assert resp.status_code == 200, resp.text
    body = resp.json()
    assert (body["total"], body["valid"], body["created"]) == (2, 2, 0)
    assert all(r["errors"] == [] for r in body["rows"])
    assert db_session.query(models.Student).filter_by(student_code="SV1001").first() is None


def test_import_creates_students_with_shared_or_own_password(client, seed, db_session):
    faculty = _faculty(db_session)
    token = login(client, "admin@test.local", "admin123")
    content = _xlsx([HEADER,
                     ["SV1001", "Nguyễn Văn An", "an@example.com", "CNTT", 2023, "Khoa Công nghệ thông tin", ""],
                     ["SV1002", "Trần Thị Bình", "binh@example.com", "", "K2024", "CNTT", "riengtu99"]])
    resp = _import(client, token, content, dry_run=False)
    assert resp.status_code == 200, resp.text
    assert resp.json()["created"] == 2

    an = db_session.query(models.Student).filter_by(student_code="SV1001").one()
    assert (an.cohort, an.faculty_id, an.major) == (2023, faculty.id, "CNTT")
    binh = db_session.query(models.Student).filter_by(student_code="SV1002").one()
    assert binh.cohort == 2024
    # Dong khong co mat khau dung mat khau chung; dong co mat khau rieng dung mat khau do.
    login(client, "an@example.com", "matkhau123")
    login(client, "binh@example.com", "riengtu99")


def test_any_error_blocks_the_whole_import_and_reports_each_row(client, seed, db_session):
    _faculty(db_session)
    # Tai khoan co san co email hop le (seed dung duoi .local, thu vien kiem tra email coi la khong hop le).
    db_session.add(models.User(email="daco@example.com", password_hash="x", role="student", full_name="Da Co"))
    db_session.flush()
    token = login(client, "admin@test.local", "admin123")
    content = _xlsx([HEADER,
                     ["SV1001", "Hợp Lệ", "ok@example.com", "", "", "", ""],
                     ["SV1001", "Trùng MSSV", "trung@example.com", "", "", "", ""],
                     ["SV0001", "MSSV Đã Có", "moi@example.com", "", "", "", ""],
                     ["SV1003", "Email Đã Có", "DaCo@Example.com", "", "", "", ""],
                     ["SV1004", "Sai Email", "khong-phai-email", "", "", "", ""],
                     ["SV1005", "Sai Khoa", "khoa@example.com", "", "", "Khoa Không Có", ""],
                     ["SV1006", "", "", "", "", "", "123"]])
    resp = _import(client, token, content, dry_run=False)
    assert resp.status_code == 200, resp.text
    body = resp.json()
    assert (body["total"], body["valid"], body["created"]) == (7, 1, 0)
    errors = {r["row"]: " | ".join(r["errors"]) for r in body["rows"]}
    assert errors[2] == ""
    assert "trùng với dòng 2" in errors[3]
    assert "MSSV đã có" in errors[4]
    assert "Email đã có" in errors[5]
    assert "Email không hợp lệ" in errors[6]
    assert "Không có Khoa" in errors[7]
    assert "Thiếu Họ tên" in errors[8] and "Thiếu Email" in errors[8] and "tối thiểu 6" in errors[8]
    # Tat ca hoac khong gi ca: dong hop le cung khong duoc tao.
    assert db_session.query(models.Student).filter_by(student_code="SV1001").first() is None


def test_csv_with_semicolons_and_headers_without_accents(client, seed):
    token = login(client, "admin@test.local", "admin123")
    content = "﻿MSSV;Ho ten;Email;Nam nhap hoc\nSV2001;Le Van C;c@example.com;2025\n".encode("utf-8")
    resp = _import(client, token, content, filename="ds.csv", dry_run=False)
    assert resp.status_code == 200, resp.text
    assert resp.json()["created"] == 1
    login(client, "c@example.com", "matkhau123")


def test_missing_required_column_is_a_clear_400(client, seed):
    token = login(client, "admin@test.local", "admin123")
    resp = _import(client, token, _xlsx([["MSSV", "Họ tên"], ["SV1", "A"]]))
    assert resp.status_code == 400
    assert "thiếu cột: Email" in resp.json()["detail"]


def test_lecturer_cannot_import_students(client, seed):
    token = login(client, "gv1@test.local", "gv123")
    resp = _import(client, token, _xlsx([HEADER]))
    assert resp.status_code == 403
