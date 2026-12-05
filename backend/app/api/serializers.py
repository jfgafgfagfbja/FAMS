"""Chuyen ORM -> schema dung chung giua nhieu router (tranh lap lai va lech du lieu)."""
from fastapi import HTTPException
from sqlalchemy.orm import Session

from app import schemas
from app.core.media import delete_media
from app.db import models
from app.services.avatar_service import face_photo_available


def face_status_of(student: models.Student) -> str:
    statuses = {e.status for e in student.embeddings}
    for status in ("approved", "pending", "rejected"):
        if status in statuses:
            return status
    return "none"


def student_out(s: models.Student, out_cls=schemas.StudentOut, **extra):
    return out_cls(
        id=s.id, student_code=s.student_code, full_name=s.user.full_name,
        major=s.major, cohort=s.cohort,
        face_enrolled=any(e.status == "approved" for e in s.embeddings),
        face_status=face_status_of(s),
        consent_given=s.consent_given, consent_version=s.consent_version,
        consent_method=s.consent_method, consent_recorded_by=s.consent_recorded_by,
        faculty_id=s.faculty_id, faculty_name=s.faculty.name if s.faculty else None,
        email=s.user.email,
        **extra,
    )


def lecturer_out(l: models.Lecturer, out_cls=schemas.LecturerOut, **extra):
    return out_cls(
        id=l.id, lecturer_code=l.lecturer_code, full_name=l.user.full_name,
        department=l.department, email=l.user.email,
        faculty_id=l.faculty_id, faculty_name=l.faculty.name if l.faculty else None,
        **extra,
    )


STUDENT_PROFILE_FIELDS = ("gender", "date_of_birth", "place_of_birth", "class_name", "enrolled_on",
                          "study_status", "education_level", "training_type", "phone", "contact_address")
LECTURER_PROFILE_FIELDS = ("gender", "academic_rank", "degree", "position", "phone", "office")


def student_profile_out(db: Session, s: models.Student, *, own: bool = False) -> schemas.StudentProfileOut:
    """own=True khi chinh SV xem: kem co bao con anh dang ky khuon mat de lay lam anh dai dien."""
    links = (db.query(models.ParentStudent).filter_by(student_id=s.id)
             .order_by(models.ParentStudent.id).all())
    parents = [
        schemas.ParentContactOut(full_name=link.parent.user.full_name, email=link.parent.user.email,
                                 phone=link.parent.phone or "")
        for link in links
    ]
    return student_out(s, out_cls=schemas.StudentProfileOut, parents=parents,
                       avatar_url=s.user.avatar or None,
                       face_photo_available=own and face_photo_available(db, s),
                       **{f: getattr(s, f) for f in STUDENT_PROFILE_FIELDS})


def lecturer_profile_out(l: models.Lecturer) -> schemas.LecturerProfileOut:
    return lecturer_out(l, out_cls=schemas.LecturerProfileOut, avatar_url=l.user.avatar or None,
                        **{f: getattr(l, f) for f in LECTURER_PROFILE_FIELDS})


def apply_profile_update(obj, data: dict) -> None:
    """Gan cac truong ho so tu body PATCH. Cot chu khong cho NULL: gui null = xoa trang ("");
    trang thai hoc gui null thi giu nguyen."""
    for field, value in data.items():
        if value is None:
            column = type(obj).__table__.columns.get(field)
            if field == "study_status":
                continue
            if column is not None and not column.nullable:
                value = ""
        setattr(obj, field, value)


def class_out(c: models.Class, student_count: int | None = None) -> schemas.ClassOut:
    return schemas.ClassOut(
        id=c.id, class_code=c.class_code, subject_name=c.subject_name,
        lecturer_id=c.lecturer_id, semester=c.semester, faculty_id=c.faculty_id,
        lecturer_name=c.lecturer.user.full_name if c.lecturer else None,
        faculty_name=c.faculty.name if c.faculty else None,
        student_count=student_count,
    )


def staff_out(st: models.Staff) -> schemas.StaffOut:
    return schemas.StaffOut(
        id=st.id, user_id=st.user_id, email=st.user.email, full_name=st.user.full_name,
        role=st.user.role, unit_id=st.unit_id, unit_code=st.unit.code,
        unit_name=st.unit.name, unit_type=st.unit.type, position=st.position,
    )


def ensure_email_available(db: Session, email: str) -> None:
    if db.query(models.User).filter(models.User.email == email).first():
        raise HTTPException(400, "Email da ton tai")


def delete_user_auth_rows(db: Session, user_id: int) -> None:
    """Xoa du lieu xac thuc phu thuoc user (OTP, refresh token) va anh dai dien truoc khi xoa user."""
    db.query(models.PasswordReset).filter_by(user_id=user_id).delete()
    db.query(models.RefreshToken).filter_by(user_id=user_id).delete()
    user = db.get(models.User, user_id)
    if user is not None and user.avatar:
        delete_media(user.avatar)


def ensure_no_audit_history(db: Session, user_id: int) -> None:
    if db.query(models.AttendanceAudit).filter_by(changed_by=user_id).first():
        raise HTTPException(
            409, "Tai khoan da co lich su sua diem danh, khong the xoa (giu lai de doi chieu)")


def room_label(schedule: models.Schedule) -> str:
    """Ten phong de hien thi: uu tien danh muc phong, con lai lay o chu cu cua lich."""
    return schedule.classroom.name if schedule.classroom is not None else schedule.room


def schedule_out(s: models.Schedule) -> schemas.ScheduleOut:
    return schemas.ScheduleOut(
        id=s.id, class_id=s.class_id, weekday=s.weekday,
        start_time=s.start_time, end_time=s.end_time,
        room=s.room, room_id=s.room_id,
        room_name=s.classroom.name if s.classroom else None,
        location_id=s.location_id,
    )
