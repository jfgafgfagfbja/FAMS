"""ho so sinh vien (hoc van + lien lac), giang vien (cong tac + lien lac), anh dai dien

Revision ID: e9a4c7b2d618
Revises: d4f8a2c6e913
Create Date: 2026-12-05

Chi them cot cho phep trong hoac co gia tri mac dinh -> du lieu cu khong phai sua.
Co y KHONG co CCCD, dan toc, ton giao, Doan/Dang (xem ghi chu o models.Student).
"""
from typing import Sequence, Union

import sqlalchemy as sa
from alembic import op

revision: str = 'e9a4c7b2d618'
down_revision: Union[str, Sequence[str], None] = 'd4f8a2c6e913'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


# Ham tao cot moi lan goi: mot sa.Column chi gan duoc vao mot bang.
def _student_columns() -> list[sa.Column]:
    return [
        sa.Column('gender', sa.String(length=10), nullable=True),
        sa.Column('date_of_birth', sa.Date(), nullable=True),
        sa.Column('place_of_birth', sa.String(length=255), nullable=False, server_default=''),
        sa.Column('class_name', sa.String(length=30), nullable=False, server_default=''),
        sa.Column('enrolled_on', sa.Date(), nullable=True),
        sa.Column('study_status', sa.String(length=20), nullable=False, server_default='studying'),
        sa.Column('education_level', sa.String(length=30), nullable=False, server_default=''),
        sa.Column('training_type', sa.String(length=50), nullable=False, server_default=''),
        sa.Column('phone', sa.String(length=20), nullable=False, server_default=''),
        sa.Column('contact_address', sa.String(length=255), nullable=False, server_default=''),
    ]


def _lecturer_columns() -> list[sa.Column]:
    return [
        sa.Column('gender', sa.String(length=10), nullable=True),
        sa.Column('academic_rank', sa.String(length=10), nullable=False, server_default=''),
        sa.Column('degree', sa.String(length=10), nullable=False, server_default=''),
        sa.Column('position', sa.String(length=100), nullable=False, server_default=''),
        sa.Column('phone', sa.String(length=20), nullable=False, server_default=''),
        sa.Column('office', sa.String(length=100), nullable=False, server_default=''),
    ]


def upgrade() -> None:
    for column in _student_columns():
        op.add_column('students', column)
    for column in _lecturer_columns():
        op.add_column('lecturers', column)
    op.add_column('users', sa.Column('avatar', sa.String(length=500), nullable=False, server_default=''))


def downgrade() -> None:
    op.drop_column('users', 'avatar')
    for column in reversed(_lecturer_columns()):
        op.drop_column('lecturers', column.name)
    for column in reversed(_student_columns()):
        op.drop_column('students', column.name)
