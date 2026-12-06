"""Gom anh khuon mat cua mot lan dang ky thanh mot ho so.

App chup 3 tu the, moi tu the mot lan goi /faces/enroll nhung gui kem cung batch_id. Ban dang ky
truoc khi co batch_id thi gom theo thoi gian: cung SV, anh sau cach anh truoc khong qua 10 phut.
"""
from collections import defaultdict
from datetime import timedelta

from app.db import models

LEGACY_GAP = timedelta(minutes=10)


def group_keys(embeddings: list[models.FaceEmbedding]) -> dict[int, str]:
    """{id anh: khoa ho so}. Khoa luon gom id SV nen khong bao gio tron anh cua hai SV."""
    keys: dict[int, str] = {}
    legacy: dict[int, list[models.FaceEmbedding]] = defaultdict(list)
    for emb in embeddings:
        if emb.batch_id:
            keys[emb.id] = f"{emb.student_id}-{emb.batch_id}"
        else:
            legacy[emb.student_id].append(emb)
    for student_id, items in legacy.items():
        items.sort(key=lambda e: (e.created_at, e.id))
        first = previous = None
        for emb in items:
            if previous is None or emb.created_at - previous.created_at > LEGACY_GAP:
                first = emb
            keys[emb.id] = f"{student_id}-cu-{first.id}"
            previous = emb
    return keys
