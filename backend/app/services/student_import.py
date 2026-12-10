"""Nhap mot loat sinh vien tu tep Excel (.xlsx) hoac CSV.

Quy trinh: doc tep -> nhan dien cot theo dong tieu de -> kiem tra tung dong (thieu truong,
email sai, MSSV/email trung trong tep hoac da co trong he thong, Khoa khong ton tai) ->
chi tao tai khoan khi KHONG co dong nao loi (tat ca hoac khong gi ca), de khong bao gio
nhap do dang mot nua danh sach.
"""
import csv
import io
import re
import unicodedata
from dataclasses import dataclass, field

from email_validator import EmailNotValidError, validate_email
from openpyxl import Workbook, load_workbook
from openpyxl.styles import Font, PatternFill
from sqlalchemy import func
from sqlalchemy.orm import Session

from app.core.security import hash_password
from app.db import models
from app.db.models import ROLE_STUDENT

MAX_ROWS = 2000
MAX_BYTES = 2 * 1024 * 1024
MIN_PASSWORD = 6

# Tieu de cot trong tep mau, dung thu tu nay.
TEMPLATE_HEADERS = ["MSSV", "Họ tên", "Email", "Ngành", "Năm nhập học", "Khoa", "Mật khẩu"]
REQUIRED = ("student_code", "full_name", "email")
_LABEL = {"student_code": "MSSV", "full_name": "Họ tên", "email": "Email"}

# Tieu de -> truong. So khop nguyen van (co dau) truoc: "khóa" la nam nhap hoc, "khoa" la
# don vi - bo dau thi hai chu trung nhau.
_EXACT = {
    "mssv": "student_code", "mã sinh viên": "student_code", "mã sv": "student_code",
    "họ tên": "full_name", "họ và tên": "full_name",
    "email": "email", "e-mail": "email", "thư điện tử": "email",
    "ngành": "major", "chuyên ngành": "major",
    "năm nhập học": "cohort", "khóa": "cohort", "khoá": "cohort", "khóa học": "cohort",
    "khoá học": "cohort", "niên khóa": "cohort", "niên khoá": "cohort",
    "khoa": "faculty", "đơn vị": "faculty",
    "mật khẩu": "password",
}
# Go khong dau: chi nhan cac ten khong nham lan duoc ("khoa" khong dau = don vi).
_PLAIN = {
    "mssv": "student_code", "ma sinh vien": "student_code", "ma sv": "student_code",
    "student_code": "student_code",
    "ho ten": "full_name", "ho va ten": "full_name", "full_name": "full_name",
    "email": "email", "e-mail": "email",
    "nganh": "major", "chuyen nganh": "major", "major": "major",
    "nam nhap hoc": "cohort", "khoa hoc": "cohort", "nien khoa": "cohort", "cohort": "cohort",
    "khoa": "faculty", "don vi": "faculty", "faculty": "faculty",
    "mat khau": "password", "password": "password",
}


def _plain(text: str) -> str:
    """Chu thuong, bo dau tieng Viet, gop khoang trang."""
    text = unicodedata.normalize("NFD", text.lower().replace("đ", "d"))
    text = "".join(c for c in text if unicodedata.category(c) != "Mn")
    return re.sub(r"\s+", " ", text).strip()


def map_header(cell: object) -> str | None:
    text = re.sub(r"\s+", " ", unicodedata.normalize("NFC", str(cell or "")).lower()).strip()
    text = re.sub(r"\s*\*$", "", text)  # "MSSV *" -> "mssv"
    return _EXACT.get(text) or _PLAIN.get(_plain(text))


@dataclass
class ImportRow:
    row: int  # so dong trong tep (dong tieu de la dong 1 neu bat dau o dau tep)
    student_code: str = ""
    full_name: str = ""
    email: str = ""
    major: str = ""
    cohort: int = 0
    faculty_id: int | None = None
    password: str = ""
    faculty_text: str = ""  # ten/ma Khoa ghi trong tep, doi ra faculty_id khi kiem tra
    errors: list[str] = field(default_factory=list)


def _cell(value: object) -> str:
    if value is None:
        return ""
    if isinstance(value, float) and value.is_integer():
        value = int(value)  # Excel luu MSSV/nam la so: 2023.0 -> "2023"
    return str(value).strip()


def read_table(filename: str, content: bytes) -> list[tuple[int, list[str]]]:
    """Tra ve cac dong (so dong, danh sach o) cua tep, bo dong trong. Loi doc tep -> ValueError."""
    if len(content) > MAX_BYTES:
        raise ValueError("Tệp quá lớn (tối đa 2 MB).")
    name = filename.lower()
    rows: list[tuple[int, list[str]]] = []
    if name.endswith(".xlsx"):
        try:
            sheet = load_workbook(io.BytesIO(content), read_only=True, data_only=True).worksheets[0]
        except Exception as exc:  # tep hong hoac khong phai xlsx that
            raise ValueError("Không đọc được tệp Excel. Hãy lưu lại dưới dạng .xlsx.") from exc
        for number, values in enumerate(sheet.iter_rows(values_only=True), start=1):
            cells = [_cell(v) for v in values]
            if any(cells):
                rows.append((number, cells))
    elif name.endswith(".csv") or name.endswith(".txt"):
        try:
            text = content.decode("utf-8-sig")
        except UnicodeDecodeError as exc:
            raise ValueError("Tệp CSV phải lưu với bảng mã UTF-8.") from exc
        try:
            dialect = csv.Sniffer().sniff(text[:4096], delimiters=",;\t")
        except csv.Error:
            dialect = csv.excel
        for number, values in enumerate(csv.reader(io.StringIO(text), dialect), start=1):
            cells = [_cell(v) for v in values]
            if any(cells):
                rows.append((number, cells))
    else:
        raise ValueError("Chỉ nhận tệp Excel (.xlsx) hoặc CSV.")
    return rows


def parse_rows(table: list[tuple[int, list[str]]]) -> list[ImportRow]:
    """Dong khac trong dau tien la tieu de; cac dong sau la sinh vien."""
    if not table:
        raise ValueError("Tệp không có dữ liệu.")
    header_number, header = table[0]
    columns = {}
    for index, cell in enumerate(header):
        key = map_header(cell)
        if key and key not in columns:
            columns[key] = index
    missing = [_LABEL[k] for k in REQUIRED if k not in columns]
    if missing:
        raise ValueError(f"Dòng tiêu đề (dòng {header_number}) thiếu cột: {', '.join(missing)}. "
                         "Hãy dùng tệp mẫu.")
    if len(table) - 1 > MAX_ROWS:
        raise ValueError(f"Mỗi lần nhập tối đa {MAX_ROWS} sinh viên.")

    result = []
    for number, cells in table[1:]:
        def get(key: str) -> str:
            index = columns.get(key)
            return cells[index] if index is not None and index < len(cells) else ""

        row = ImportRow(row=number, student_code=get("student_code"), full_name=get("full_name"),
                        email=get("email"), major=get("major"), password=get("password"))
        cohort = get("cohort")
        if cohort:
            digits = re.sub(r"\D", "", cohort)
            if digits and len(digits) <= 4:
                row.cohort = int(digits)
            else:
                row.errors.append(f"Năm nhập học không hợp lệ: {cohort}")
        row.faculty_text = get("faculty")
        result.append(row)
    return result


def validate(db: Session, rows: list[ImportRow], default_password: str) -> None:
    """Ghi loi vao tung dong. Kiem tra ca trung trong tep lan trung voi du lieu da co."""
    faculties = db.query(models.Unit).filter(models.Unit.type == models.UNIT_FACULTY).all()
    faculty_by_key = {}
    for unit in faculties:
        faculty_by_key[_plain(unit.name)] = unit.id
        faculty_by_key[_plain(unit.code)] = unit.id

    codes = [r.student_code for r in rows if r.student_code]
    emails = [r.email.lower() for r in rows if r.email]
    taken_codes = {c for (c,) in db.query(models.Student.student_code)
                   .filter(models.Student.student_code.in_(codes)).all()} if codes else set()
    taken_emails = {e.lower() for (e,) in db.query(models.User.email)
                    .filter(func.lower(models.User.email).in_(emails)).all()} if emails else set()

    seen_codes: dict[str, int] = {}
    seen_emails: dict[str, int] = {}
    for row in rows:
        for key in REQUIRED:
            if not getattr(row, key):
                row.errors.append(f"Thiếu {_LABEL[key]}")
        if row.student_code:
            if len(row.student_code) > 20:
                row.errors.append("MSSV dài quá 20 ký tự")
            if row.student_code in taken_codes:
                row.errors.append("MSSV đã có trong hệ thống")
            if row.student_code in seen_codes:
                row.errors.append(f"MSSV trùng với dòng {seen_codes[row.student_code]}")
            seen_codes.setdefault(row.student_code, row.row)
        if row.email:
            try:
                row.email = validate_email(row.email, check_deliverability=False).normalized
            except EmailNotValidError:
                row.errors.append("Email không hợp lệ")
            key = row.email.lower()
            if key in taken_emails:
                row.errors.append("Email đã có trong hệ thống")
            if key in seen_emails:
                row.errors.append(f"Email trùng với dòng {seen_emails[key]}")
            seen_emails.setdefault(key, row.row)
        if len(row.major) > 100:
            row.errors.append("Ngành dài quá 100 ký tự")
        if row.faculty_text:
            row.faculty_id = faculty_by_key.get(_plain(row.faculty_text))
            if row.faculty_id is None:
                row.errors.append(f"Không có Khoa \"{row.faculty_text}\"")
        password = row.password or default_password
        if not password:
            row.errors.append("Thiếu mật khẩu (điền cột Mật khẩu hoặc mật khẩu chung)")
        elif len(password) < MIN_PASSWORD:
            row.errors.append(f"Mật khẩu tối thiểu {MIN_PASSWORD} ký tự")


def create_all(db: Session, rows: list[ImportRow], default_password: str) -> int:
    """Tao tai khoan cho moi dong (da kiem tra, khong co loi). Mat khau chung chi bam mot lan:
    bam bcrypt tung dong thi vai tram dong mat hang phut."""
    shared_hash = hash_password(default_password) if default_password else None
    for row in rows:
        password_hash = hash_password(row.password) if row.password else shared_hash
        user = models.User(email=row.email, password_hash=password_hash,
                           role=ROLE_STUDENT, full_name=row.full_name)
        db.add(user)
        db.flush()
        db.add(models.Student(user_id=user.id, student_code=row.student_code, major=row.major,
                              cohort=row.cohort, faculty_id=row.faculty_id))
    db.commit()
    return len(rows)


def template_xlsx() -> bytes:
    """Tep mau: trang "Danh sách" chi co dong tieu de; trang "Hướng dẫn" giai thich tung cot."""
    workbook = Workbook()
    sheet = workbook.active
    sheet.title = "Danh sách"
    sheet.append(TEMPLATE_HEADERS)
    fill = PatternFill("solid", fgColor="DDEBF7")
    for cell in sheet[1]:
        cell.font = Font(bold=True)
        cell.fill = fill
    for column, width in zip("ABCDEFG", (14, 28, 32, 26, 14, 30, 16)):
        sheet.column_dimensions[column].width = width
    sheet.freeze_panes = "A2"

    guide = workbook.create_sheet("Hướng dẫn")
    guide.append(["Cột", "Bắt buộc", "Ghi chú", "Ví dụ"])
    for cell in guide[1]:
        cell.font = Font(bold=True)
    guide.append(["MSSV", "Có", "Tối đa 20 ký tự, không trùng", "2351220206"])
    guide.append(["Họ tên", "Có", "", "Nguyễn Văn An"])
    guide.append(["Email", "Có", "Dùng để đăng nhập, không trùng", "2351220206@dau.edu.vn"])
    guide.append(["Ngành", "Không", "", "Công nghệ thông tin"])
    guide.append(["Năm nhập học", "Không", "Số năm, ví dụ 2023 (hoặc K2023)", "2023"])
    guide.append(["Khoa", "Không", "Tên hoặc mã Khoa đúng như trong hệ thống", "Khoa Công nghệ thông tin"])
    guide.append(["Mật khẩu", "Không", "Để trống thì dùng mật khẩu chung nhập trên màn hình", ""])
    for column, width in zip("ABCD", (16, 10, 52, 30)):
        guide.column_dimensions[column].width = width
    output = io.BytesIO()
    workbook.save(output)
    return output.getvalue()
