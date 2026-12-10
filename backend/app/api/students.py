from fastapi import APIRouter, Depends, File, Form, HTTPException, Response, UploadFile
from sqlalchemy import or_
from sqlalchemy.orm import Session

from app import schemas
from app.api.auth import reset_password_by_manager
from app.api.serializers import (apply_profile_update, delete_user_auth_rows,
                                 ensure_email_available, student_out, student_profile_out)
from app.core.authz import (STUDENT_MANAGERS, ensure_student_view, filter_students,
                            validate_faculty_id)
from app.core import consent as consent_policy
from app.core.config import settings
from app.core.security import get_current_user, hash_password, require_roles
from app.db import models
from app.db.database import get_db
from app.services import student_import
from app.services.consent_service import record_consent, withdraw_consent
from app.db.models import (FACULTY_ROLES, ROLE_ADMIN, ROLE_AFFAIRS, ROLE_LECTURER, ROLE_STUDENT,
                           ROLE_TRAINING)

router = APIRouter(prefix="/students", tags=["students"])

STUDENT_LIST_VIEWERS = (ROLE_ADMIN, ROLE_TRAINING, ROLE_AFFAIRS, *FACULTY_ROLES, ROLE_LECTURER)
ATTENDANCE_DETAIL_VIEWERS = (ROLE_ADMIN, ROLE_TRAINING, ROLE_AFFAIRS, *FACULTY_ROLES)


def _get_student_or_404(db: Session, student_id: int) -> models.Student:
    student = db.get(models.Student, student_id)
    if not student:
        raise HTTPException(404, "Sinh vien khong ton tai")
    return student


@router.post("", response_model=schemas.StudentOut)
def create_student(
    body: schemas.StudentCreate,
    db: Session = Depends(get_db),
    _user: models.User = Depends(require_roles(*STUDENT_MANAGERS)),
):
    ensure_email_available(db, body.email)
    if db.query(models.Student).filter_by(student_code=body.student_code).first():
        raise HTTPException(400, "MSSV da ton tai")
    validate_faculty_id(db, body.faculty_id)

    user = models.User(email=body.email, password_hash=hash_password(body.password),
                       role=ROLE_STUDENT, full_name=body.full_name)
    db.add(user)
    db.flush()
    student = models.Student(user_id=user.id, student_code=body.student_code,
                             major=body.major, cohort=body.cohort, faculty_id=body.faculty_id)
    db.add(student)
    db.commit()
    db.refresh(student)
    return student_out(student)


@router.get("", response_model=list[schemas.StudentOut])
def list_students(
    response: Response,
    q: str | None = None,
    faculty_id: int | None = None,
    limit: int | None = None,
    offset: int = 0,
    db: Session = Depends(get_db),
    user: models.User = Depends(require_roles(*STUDENT_LIST_VIEWERS)),
):
    """Danh sach SV trong pham vi xem cua user (Khoa: SV thuoc Khoa, GV: SV lop minh
    day), loc theo q (MSSV hoac ho ten)/faculty_id va phan trang qua limit/offset.
    Khong truyen limit -> tra ve toan bo. Tong so ban ghi tra qua header X-Total-Count."""
    query = db.query(models.Student).join(models.User, models.Student.user_id == models.User.id)
    query = filter_students(query, user, db)
    if q:
        like = f"%{q}%"
        query = query.filter(or_(models.Student.student_code.ilike(like),
                                 models.User.full_name.ilike(like)))
    if faculty_id is not None:
        query = query.filter(models.Student.faculty_id == faculty_id)

    response.headers["X-Total-Count"] = str(query.count())
    query = query.order_by(models.Student.student_code).offset(offset)
    if limit is not None:
        query = query.limit(limit)
    return [student_out(s) for s in query.all()]


@router.get("/import-template")
def student_import_template(_user: models.User = Depends(require_roles(*STUDENT_MANAGERS))):
    """Tep Excel mau de nhap danh sach SV (trang Danh sach + trang Huong dan)."""
    return Response(
        content=student_import.template_xlsx(),
        media_type="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        headers={"Content-Disposition": 'attachment; filename="mau_nhap_sinh_vien.xlsx"'},
    )


@router.post("/import", response_model=schemas.StudentImportOut)
async def import_students(
    file: UploadFile = File(..., description="Excel (.xlsx) hoac CSV, dong dau la tieu de cot"),
    default_password: str = Form("", description="Mat khau ban dau cho dong khong co cot Mat khau"),
    dry_run: bool = Form(True, description="true: chi kiem tra, khong tao tai khoan"),
    db: Session = Depends(get_db),
    _user: models.User = Depends(require_roles(*STUDENT_MANAGERS)),
):
    """Nhap mot loat SV. Luon kiem tra toan bo tep truoc; chi tao tai khoan khi dry_run=false
    va KHONG co dong nao loi (tat ca hoac khong gi ca)."""
    content = await file.read(student_import.MAX_BYTES + 1)
    try:
        rows = student_import.parse_rows(student_import.read_table(file.filename or "", content))
    except ValueError as exc:
        raise HTTPException(400, str(exc)) from exc
    student_import.validate(db, rows, default_password)
    valid = sum(1 for r in rows if not r.errors)
    created = 0
    if not dry_run and rows and valid == len(rows):
        created = student_import.create_all(db, rows, default_password)
    return schemas.StudentImportOut(
        total=len(rows), valid=valid, created=created,
        rows=[schemas.StudentImportRow(row=r.row, student_code=r.student_code, full_name=r.full_name,
                                       email=r.email, errors=r.errors) for r in rows],
    )


@router.get("/consent-policy", response_model=schemas.ConsentPolicyOut)
def consent_policy_text(_user: models.User = Depends(get_current_user)):
    """Noi dung dong y su dung du lieu khuon mat dang hien hanh (co phien ban)."""
    return schemas.ConsentPolicyOut(
        version=consent_policy.CONSENT_VERSION, title=consent_policy.CONSENT_TITLE,
        items=consent_policy.consent_items(), checkbox=consent_policy.CONSENT_CHECKBOX)


@router.get("/me", response_model=schemas.StudentOut)
def get_my_student_record(
    db: Session = Depends(get_db),
    user: models.User = Depends(get_current_user),
):
    if user.role != ROLE_STUDENT:
        raise HTTPException(403, "Chi sinh vien moi co ho so nay")
    student = db.query(models.Student).filter_by(user_id=user.id).first()
    if not student:
        raise HTTPException(404, "Khong tim thay ho so sinh vien")
    return student_out(student)


def _my_student(db: Session, user: models.User) -> models.Student:
    if user.role != ROLE_STUDENT:
        raise HTTPException(403, "Chi sinh vien moi co ho so nay")
    student = db.query(models.Student).filter_by(user_id=user.id).first()
    if not student:
        raise HTTPException(404, "Khong tim thay ho so sinh vien")
    return student


@router.get("/me/profile", response_model=schemas.StudentProfileOut)
def get_my_profile(
    db: Session = Depends(get_db),
    user: models.User = Depends(get_current_user),
):
    """Trang "Thông tin sinh viên": hoc van, lien lac, phu huynh da lien ket."""
    return student_profile_out(db, _my_student(db, user), own=True)


@router.patch("/me/contact", response_model=schemas.StudentProfileOut)
def update_my_contact(
    body: schemas.StudentContactUpdate,
    db: Session = Depends(get_db),
    user: models.User = Depends(get_current_user),
):
    """SV chi tu sua dien thoai + dia chi lien he; phan con lai do P.CTSV nhap."""
    student = _my_student(db, user)
    apply_profile_update(student, body.model_dump(exclude_unset=True))
    db.commit()
    db.refresh(student)
    return student_profile_out(db, student, own=True)


def compute_student_attendance(
    db: Session, student: models.Student, semester: str | None,
) -> list[schemas.MyClassAttendanceOut]:
    """Chuyen can chi tiet cua 1 SV, loc theo hoc ky (Class.semester, dang luu
    "YYYY.N"). Khong truyen semester -> lay hoc ky moi nhat (so sanh chuoi) trong
    cac lop da ghi danh. Gom san danh sach tung buoi hoc (ngay, trang thai, gio
    ghi nhan, anh bang chung, vi tri GPS neu la selfie) trong 1 lan goi, tranh N+1.

    Dung chung cho SV tu xem, phu huynh xem con va phong ban xem 1 SV."""
    enrollments = student.enrollments
    if not enrollments:
        return []

    target_semester = semester or max((e.clazz.semester for e in enrollments), default=None)
    if not target_semester:
        return []

    result = []
    for enrollment in enrollments:
        clazz = enrollment.clazz
        if clazz.semester != target_semester:
            continue

        sessions = (
            db.query(models.AttendanceSession)
            .join(models.Schedule)
            .filter(models.Schedule.class_id == clazz.id,
                    models.AttendanceSession.status == "closed")
            .order_by(models.AttendanceSession.session_date)
            .all()
        )
        records_by_session = {}
        if sessions:
            records_by_session = {
                r.session_id: r
                for r in db.query(models.AttendanceRecord)
                .filter(models.AttendanceRecord.session_id.in_([s.id for s in sessions]),
                        models.AttendanceRecord.student_id == student.id)
                .all()
            }

        counts = {"present": 0, "late": 0, "absent": 0, "excused": 0, "manual": 0}
        session_details = []
        for s in sessions:
            r = records_by_session.get(s.id)
            if r:
                counts[r.status] = counts.get(r.status, 0) + 1
            session_details.append(schemas.MyAttendanceSessionOut(
                session_id=s.id, session_date=s.session_date,
                status=r.status if r else None,
                checked_at=r.checked_at if r else None,
                confidence=r.confidence if r else None,
                evidence_image=r.evidence_image if r else None,
                record_id=r.id if r else None,
                source=r.source if r else None,
                latitude=r.latitude if r else None,
                longitude=r.longitude if r else None,
                location_accuracy=r.location_accuracy if r else None,
                distance_m=r.distance_m if r else None,
            ))

        total_sessions = len(sessions)
        absent_ratio = counts["absent"] / total_sessions if total_sessions else 0
        lecturer = db.get(models.Lecturer, clazz.lecturer_id)
        result.append(schemas.MyClassAttendanceOut(
            class_id=clazz.id, class_code=clazz.class_code, subject_name=clazz.subject_name,
            semester=clazz.semester, lecturer_name=lecturer.user.full_name,
            lecturer_email=lecturer.user.email,
            **counts, total_sessions=total_sessions, absent_ratio=absent_ratio,
            warn_ratio=settings.ABSENCE_WARN_RATIO,
            warning=absent_ratio >= settings.ABSENCE_WARN_RATIO,
            sessions=session_details,
        ))
    return result


@router.get("/me/attendance", response_model=list[schemas.MyClassAttendanceOut])
def get_my_attendance(
    semester: str | None = None,
    db: Session = Depends(get_db),
    user: models.User = Depends(get_current_user),
):
    if user.role != ROLE_STUDENT:
        raise HTTPException(403, "Chi sinh vien moi xem duoc muc nay")
    student = db.query(models.Student).filter_by(user_id=user.id).first()
    if not student:
        raise HTTPException(404, "Khong tim thay ho so sinh vien")
    return compute_student_attendance(db, student, semester)


@router.get("/{student_id}", response_model=schemas.StudentOut)
def get_student(
    student_id: int,
    db: Session = Depends(get_db),
    user: models.User = Depends(require_roles(*STUDENT_LIST_VIEWERS)),
):
    return student_out(ensure_student_view(user, student_id, db))


@router.get("/{student_id}/profile", response_model=schemas.StudentProfileOut)
def get_student_profile(
    student_id: int,
    db: Session = Depends(get_db),
    user: models.User = Depends(require_roles(*ATTENDANCE_DETAIL_VIEWERS)),
):
    """Ho so day du cho phong ban/Khoa. GV khong co quyen nay (chi can StudentOut de diem
    danh) - thu it nhat, chia se it nhat du lieu ca nhan."""
    return student_profile_out(db, ensure_student_view(user, student_id, db))


@router.get("/{student_id}/attendance", response_model=list[schemas.MyClassAttendanceOut])
def get_student_attendance(
    student_id: int,
    semester: str | None = None,
    db: Session = Depends(get_db),
    user: models.User = Depends(require_roles(*ATTENDANCE_DETAIL_VIEWERS)),
):
    """Phong ban/Khoa xem chuyen can chi tiet 1 SV (vd de duyet don xin phep)."""
    student = ensure_student_view(user, student_id, db)
    return compute_student_attendance(db, student, semester)


@router.patch("/{student_id}", response_model=schemas.StudentOut)
def update_student(
    student_id: int,
    body: schemas.StudentUpdate,
    db: Session = Depends(get_db),
    _user: models.User = Depends(require_roles(*STUDENT_MANAGERS)),
):
    student = _get_student_or_404(db, student_id)
    data = body.model_dump(exclude_unset=True)
    if "faculty_id" in data:
        validate_faculty_id(db, data["faculty_id"])
    if "full_name" in data:
        student.user.full_name = data.pop("full_name")
    apply_profile_update(student, data)
    db.commit()
    db.refresh(student)
    return student_out(student)


@router.delete("/{student_id}")
def delete_student(
    student_id: int,
    db: Session = Depends(get_db),
    _user: models.User = Depends(require_roles(*STUDENT_MANAGERS)),
):
    student = _get_student_or_404(db, student_id)
    if student.enrollments or student.embeddings:
        raise HTTPException(
            409, "Sinh vien da co du lieu dang ky lop/khuon mat, khong the xoa truc tiep")
    if db.query(models.AttendanceRecord).filter_by(student_id=student_id).first():
        raise HTTPException(
            409, "Sinh vien da co du lieu diem danh, khong the xoa (giu lai de doi chieu)")

    user = student.user
    db.query(models.ParentStudent).filter_by(student_id=student_id).delete()
    delete_user_auth_rows(db, user.id)
    db.delete(student)
    db.delete(user)
    db.commit()
    return {"ok": True}


@router.post("/{student_id}/reset-password")
def reset_student_password(
    student_id: int,
    body: schemas.ManagerResetPasswordRequest,
    db: Session = Depends(get_db),
    _user: models.User = Depends(require_roles(*STUDENT_MANAGERS)),
):
    reset_password_by_manager(db, _get_student_or_404(db, student_id).user, body.new_password)
    return {"ok": True}


@router.post("/{student_id}/consent")
def give_consent(
    student_id: int,
    body: schemas.ConsentRequest,
    db: Session = Depends(get_db),
    user: models.User = Depends(get_current_user),
):
    """Ghi nhan dong y su dung du lieu khuon mat.

    - Chinh SV: method="self", sau khi doc noi dung trong app.
    - P.CTSV/admin: chi method="paper" - SV da ky ban giay, can bo nhap thay; ghi lai ten
      can bo da nhap. Can bo khong "dong y thay" SV khi khong co giay.
    Bat buoc gui dung phien ban noi dung dang hien hanh: dong y voi dung cai da doc.
    """
    student = _get_student_or_404(db, student_id)
    is_self = user.role == ROLE_STUDENT and student.user_id == user.id
    if not is_self and user.role not in STUDENT_MANAGERS:
        raise HTTPException(403, "Chi sinh vien hoac admin/P.CTSV moi xac nhan duoc dong y")
    if not body.agreed:
        raise HTTPException(400, "Can tick xac nhan dong y")
    if body.version != consent_policy.CONSENT_VERSION:
        raise HTTPException(409, "Noi dung dong y da thay doi, vui long doc lai noi dung moi")
    expected = consent_policy.METHOD_SELF if is_self else consent_policy.METHOD_PAPER
    if body.method != expected:
        raise HTTPException(
            400, "Sinh vien tu xac nhan trong ung dung" if is_self
            else "Can bo chi nhap dong y khi sinh vien da ky ban giay (method=paper)")
    record_consent(student, expected, user.email)
    db.commit()
    return {"ok": True, "consent_given": True, "version": student.consent_version,
            "method": student.consent_method}


@router.post("/{student_id}/consent/withdraw")
def withdraw_student_consent(
    student_id: int,
    db: Session = Depends(get_db),
    user: models.User = Depends(get_current_user),
):
    """Rut dong y: xoa ngay toan bo anh va vector khuon mat. SV tu rut, hoac P.CTSV/admin
    lam thay khi SV nop don."""
    student = _get_student_or_404(db, student_id)
    is_self = user.role == ROLE_STUDENT and student.user_id == user.id
    if not is_self and user.role not in STUDENT_MANAGERS:
        raise HTTPException(403, "Chi sinh vien hoac admin/P.CTSV moi rut duoc dong y")
    deleted = withdraw_consent(db, student)
    db.commit()
    return {"ok": True, "consent_given": False, "deleted": deleted}
