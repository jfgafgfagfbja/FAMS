import uuid
from typing import Annotated

from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile
from sqlalchemy.orm import Session

from app import schemas
from app.core.authz import STUDENT_MANAGERS, can_view_student
from app.core.config import settings
from app.core.media import delete_media
from app.core.security import get_current_user, require_roles
from app.db import models
from app.db.database import get_db
from app.db.models import ROLE_LECTURER, ROLE_STUDENT
from app.services import face_service
from app.services.consent_service import withdraw_consent
from app.services.face_groups import group_keys

router = APIRouter(prefix="/faces", tags=["faces"])

# App gui moi tu the mot lan goi (front.jpg, left.jpg, right.jpg): ten tep cho biet tu the.
_POSES = {"front", "left", "right"}


def _my_student(db: Session, user: models.User) -> models.Student:
    student = db.query(models.Student).filter_by(user_id=user.id).first()
    if not student:
        raise HTTPException(404, "Khong tim thay ho so sinh vien")
    return student


@router.post("/enroll/{student_id}", response_model=schemas.EnrollResult)
async def enroll(
    student_id: int,
    images: list[UploadFile] = File(..., description="1 hoac nhieu anh khuon mat"),
    batch: Annotated[str | None, Form(pattern=r"^[0-9a-f]{32}$",
                                      description="Ma chung cua mot lan dang ky")] = None,
    db: Session = Depends(get_db),
    user: models.User = Depends(get_current_user),
):
    """Dang ky khuon mat: nhan 1+ anh, moi anh -> 1 embedding trang thai "pending".
    Duoc thuc hien boi: chinh SV, admin/P.CTSV, hoac giang vien voi SV lop minh day.
    ok=True khi TAT CA anh trong lan goi nay dat."""
    student = db.get(models.Student, student_id)
    if not student:
        raise HTTPException(404, "Sinh vien khong ton tai")
    is_self = user.role == ROLE_STUDENT and student.user_id == user.id
    is_manager = user.role in STUDENT_MANAGERS
    is_own_lecturer = user.role == ROLE_LECTURER and can_view_student(user, student, db)
    if not (is_self or is_manager or is_own_lecturer):
        raise HTTPException(403, "Khong co quyen dang ky khuon mat cho sinh vien nay")
    if not student.consent_given:
        raise HTTPException(
            400, "Sinh vien chua xac nhan dong y thu thap du lieu khuon mat "
                 "(goi POST /students/{id}/consent truoc)")

    # App gui 3 tu the qua 3 lan goi voi cung ma; khong gui ma thi moi lan goi la mot ho so.
    batch_id = batch or uuid.uuid4().hex
    ok_count, messages = 0, []
    for img in images:
        data = await img.read()
        stem = (img.filename or "").rsplit(".", 1)[0]
        try:
            ok, msg = face_service.enroll_face(db, student_id, data, batch_id=batch_id,
                                               pose=stem if stem in _POSES else "")
        except ValueError as e:
            ok, msg = False, str(e)
        if ok:
            ok_count += 1
        messages.append(f"{img.filename}: {msg}")

    all_ok = ok_count == len(images) and ok_count > 0
    return schemas.EnrollResult(
        ok=all_ok,
        message="; ".join(messages),
        num_embeddings=ok_count,
    )


@router.get("/mine", response_model=list[schemas.FaceMineOut])
def my_faces(
    db: Session = Depends(get_db),
    user: models.User = Depends(require_roles(ROLE_STUDENT)),
):
    """SV xem trang thai cac anh khuon mat da dang ky (kem ly do neu bi tu choi)."""
    student = _my_student(db, user)
    embeddings = (
        db.query(models.FaceEmbedding)
        .filter_by(student_id=student.id)
        .order_by(models.FaceEmbedding.created_at.desc(), models.FaceEmbedding.id.desc())
        .all()
    )
    keys = group_keys(embeddings)
    return [schemas.FaceMineOut(id=e.id, status=e.status, reject_reason=e.reject_reason or "",
                                created_at=e.created_at, pose=e.pose or "", group_key=keys[e.id],
                                source_image=e.source_image or None)
            for e in embeddings]


@router.delete("/mine")
def delete_my_faces(
    db: Session = Depends(get_db),
    user: models.User = Depends(require_roles(ROLE_STUDENT)),
):
    """SV tu xoa TOAN BO du lieu khuon mat cua minh va rut lai dong y thu thap - sau do
    khong diem danh bang khuon mat duoc nua cho toi khi dong y + dang ky lai."""
    student = _my_student(db, user)
    deleted = withdraw_consent(db, student)
    db.commit()
    return {"ok": True, "deleted": deleted}


@router.get("/pending", response_model=list[schemas.FacePendingOut])
def list_pending(
    db: Session = Depends(get_db),
    _user: models.User = Depends(require_roles(*STUDENT_MANAGERS)),
):
    """Danh sach embedding cho duyet, kem anh doi chieu va canh bao trung voi SV khac
    (neu co) - so sanh cosine chi voi embedding da duoc duyet."""
    pending = (
        db.query(models.FaceEmbedding)
        .filter(models.FaceEmbedding.status == "pending")
        .order_by(models.FaceEmbedding.created_at)
        .all()
    )

    keys = group_keys(pending)
    result = []
    for emb in pending:
        distance = models.FaceEmbedding.embedding.cosine_distance(list(emb.embedding))
        nearest = (
            db.query(models.FaceEmbedding.student_id, distance.label("distance"))
            .filter(models.FaceEmbedding.student_id != emb.student_id,
                    models.FaceEmbedding.status == "approved")
            .order_by(distance)
            .first()
        )

        duplicate_warning = False
        dup_code = dup_sim = None
        if nearest is not None:
            other_student_id, dist = nearest
            similarity = round(1 - dist, 3)
            if similarity > settings.DUPLICATE_THRESHOLD:
                duplicate_warning = True
                dup_sim = similarity
                other_student = db.get(models.Student, other_student_id)
                dup_code = other_student.student_code if other_student else None

        result.append(schemas.FacePendingOut(
            id=emb.id, student_id=emb.student_id,
            student_code=emb.student.student_code, full_name=emb.student.user.full_name,
            source_image=emb.source_image, created_at=emb.created_at,
            duplicate_warning=duplicate_warning,
            duplicate_student_code=dup_code, duplicate_similarity=dup_sim,
            pose=emb.pose or "", group_key=keys[emb.id],
        ))
    return result


def _decide(db: Session, embedding_id: int) -> models.FaceEmbedding:
    emb = db.get(models.FaceEmbedding, embedding_id)
    if not emb:
        raise HTTPException(404, "Khong tim thay embedding")
    return emb


def _discard_review_image(emb: models.FaceEmbedding) -> None:
    """Anh doi chieu chi phuc vu viec duyet - xoa ngay khi da co quyet dinh."""
    delete_media(emb.source_image)
    emb.source_image = ""


def _apply_decision(emb: models.FaceEmbedding, approve: bool, reason: str) -> None:
    emb.status = "approved" if approve else "rejected"
    emb.reject_reason = "" if approve else reason
    _discard_review_image(emb)


@router.patch("/decide")
def decide_group(
    body: schemas.FaceGroupDecision,
    db: Session = Depends(get_db),
    _user: models.User = Depends(require_roles(*STUDENT_MANAGERS)),
):
    """Duyet/tu choi ca ho so mot lan: tat ca hoac khong anh nao (khong de ho so do dang)."""
    reason = body.reason.strip()
    if not body.approve and not reason:
        raise HTTPException(400, "Can nhap ly do tu choi")
    ids = sorted(set(body.ids))
    embeddings = db.query(models.FaceEmbedding).filter(models.FaceEmbedding.id.in_(ids)).all()
    if len(embeddings) != len(ids):
        raise HTTPException(404, "Khong tim thay mot so anh trong ho so")
    if len({e.student_id for e in embeddings}) != 1:
        raise HTTPException(400, "Cac anh phai cua cung mot sinh vien")
    if any(e.status != "pending" for e in embeddings):
        raise HTTPException(409, "Ho so da duoc xu ly, hay tai lai danh sach")
    for emb in embeddings:
        _apply_decision(emb, body.approve, reason)
    db.commit()
    return {"ok": True, "count": len(embeddings)}


@router.patch("/{embedding_id}/approve")
def approve_face(
    embedding_id: int,
    db: Session = Depends(get_db),
    _user: models.User = Depends(require_roles(*STUDENT_MANAGERS)),
):
    _apply_decision(_decide(db, embedding_id), True, "")
    db.commit()
    return {"ok": True}


@router.patch("/{embedding_id}/reject")
def reject_face(
    embedding_id: int,
    body: schemas.FaceRejectBody,
    db: Session = Depends(get_db),
    _user: models.User = Depends(require_roles(*STUDENT_MANAGERS)),
):
    emb = _decide(db, embedding_id)
    if not body.reason.strip():
        raise HTTPException(400, "Can nhap ly do tu choi")
    _apply_decision(emb, False, body.reason.strip())
    db.commit()
    return {"ok": True}
