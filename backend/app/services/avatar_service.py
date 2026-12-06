"""Anh dai dien nguoi dung.

Luu trong EVIDENCE_DIR/avatars/<user_id>/ (cung co che URL co chu ky voi anh bang chung) nhung
KHONG thuoc dien don anh qua han (xem evidence_cleanup). Anh luon duoc giai ma roi ma hoa lai:
cat vuong o giua, toi da 512px, JPEG - bo het EXIF (vi tri GPS, may chup...) cua anh goc.

"Lay tu anh dang ky khuon mat": anh mat cat de can bo doi chieu chi ton tai khi con cho duyet
(duyet/tu choi xong la xoa - face_service, faces._discard_review_image). Chi chinh SV duoc chon
dung no; khi do tao mot BAN SAO rieng lam anh dai dien, anh duyet van bi xoa nhu cu.
"""
import os
import uuid

import cv2
import numpy as np
from sqlalchemy.orm import Session

from app.core.config import settings
from app.core.media import MEDIA_PREFIX, delete_media, media_file_path
from app.db import models

AVATAR_DIR = "avatars"
MAX_UPLOAD_BYTES = 5 * 1024 * 1024
AVATAR_SIZE = 512


def _square_jpeg(image_bytes: bytes) -> bytes:
    img = cv2.imdecode(np.frombuffer(image_bytes, dtype=np.uint8), cv2.IMREAD_COLOR)
    if img is None or img.size == 0:
        raise ValueError("Khong doc duoc anh (chi nhan JPEG, PNG, WebP)")
    h, w = img.shape[:2]
    side = min(h, w)
    top, left = (h - side) // 2, (w - side) // 2
    img = img[top:top + side, left:left + side]
    if side > AVATAR_SIZE:
        img = cv2.resize(img, (AVATAR_SIZE, AVATAR_SIZE), interpolation=cv2.INTER_AREA)
    ok, buf = cv2.imencode(".jpg", img, [cv2.IMWRITE_JPEG_QUALITY, 88])
    if not ok:
        raise ValueError("Khong luu duoc anh")
    return buf.tobytes()


def save_avatar(user: models.User, image_bytes: bytes) -> None:
    """Thay anh dai dien cua user (chua commit). Anh cu bi xoa."""
    data = _square_jpeg(image_bytes)
    rel_dir = os.path.join(AVATAR_DIR, str(user.id))
    os.makedirs(os.path.join(settings.EVIDENCE_DIR, rel_dir), exist_ok=True)
    filename = f"{uuid.uuid4().hex}.jpg"
    with open(os.path.join(settings.EVIDENCE_DIR, rel_dir, filename), "wb") as f:
        f.write(data)
    delete_media(user.avatar)
    user.avatar = f"{MEDIA_PREFIX}{AVATAR_DIR}/{user.id}/{filename}"


def remove_avatar(user: models.User) -> None:
    delete_media(user.avatar)
    user.avatar = ""


def _pending_face_image(db: Session, student: models.Student) -> str | None:
    """Duong dan that cua anh dang ky khuon mat con tren dia (chi khi con cho duyet): uu tien anh
    chup thang cua lan dang ky gan nhat, khong co thi anh moi nhat."""
    embeddings = (db.query(models.FaceEmbedding)
                  .filter(models.FaceEmbedding.student_id == student.id,
                          models.FaceEmbedding.source_image != "")
                  .order_by(models.FaceEmbedding.id.desc()).all())
    if embeddings and embeddings[0].batch_id:
        latest = embeddings[0].batch_id
        embeddings.sort(key=lambda e: not (e.batch_id == latest and e.pose == "front"))
    for emb in embeddings:
        if not emb.source_image.startswith(MEDIA_PREFIX):
            continue
        full = media_file_path(emb.source_image[len(MEDIA_PREFIX):])
        if full and os.path.isfile(full):
            return full
    return None


def face_photo_available(db: Session, student: models.Student) -> bool:
    return _pending_face_image(db, student) is not None


def avatar_from_face(db: Session, user: models.User, student: models.Student) -> None:
    """SV chon dung anh dang ky khuon mat (con cho duyet) lam anh dai dien. LookupError khi
    khong con anh nao (da duyet/tu choi thi anh da bi xoa)."""
    path = _pending_face_image(db, student)
    if path is None:
        raise LookupError("Khong con anh dang ky khuon mat nao (anh bi xoa sau khi duyet)")
    with open(path, "rb") as f:
        save_avatar(user, f.read())
