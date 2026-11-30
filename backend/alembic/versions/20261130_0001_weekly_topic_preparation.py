"""Store published conversation directions and opening questions."""

import sqlalchemy as sa
from alembic import op

revision = "20261130_0001"
down_revision = "20261128_0001"
branch_labels = None
depends_on = None


def upgrade():
    op.add_column("weekly_topics", sa.Column("prep_card", sa.JSON(), nullable=True))


def downgrade():
    op.drop_column("weekly_topics", "prep_card")
