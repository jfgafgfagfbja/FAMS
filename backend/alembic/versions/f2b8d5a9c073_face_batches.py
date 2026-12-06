"""anh khuon mat: ma chung cua mot lan dang ky (batch_id) va tu the (pose)

Revision ID: f2b8d5a9c073
Revises: e9a4c7b2d618
Create Date: 2026-12-06

Ban cu de batch_id NULL: app gom theo thoi gian (services/face_groups.py), khong can sua du lieu.
"""
from typing import Sequence, Union

import sqlalchemy as sa
from alembic import op

revision: str = 'f2b8d5a9c073'
down_revision: Union[str, Sequence[str], None] = 'e9a4c7b2d618'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column('face_embeddings', sa.Column('batch_id', sa.String(length=32), nullable=True))
    op.add_column('face_embeddings', sa.Column('pose', sa.String(length=10), nullable=False, server_default=''))


def downgrade() -> None:
    op.drop_column('face_embeddings', 'pose')
    op.drop_column('face_embeddings', 'batch_id')
