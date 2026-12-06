"""Track uninterpretable grammar feedback."""

from alembic import op
import sqlalchemy as sa

revision = "20261206_0001"
down_revision = "20261202_0001"
branch_labels = None
depends_on = None


def upgrade() -> None:
    with op.batch_alter_table("grammar_feedback") as batch_op:
        batch_op.add_column(sa.Column("status", sa.String(length=20), nullable=False, server_default="natural"))
    op.execute("UPDATE grammar_feedback SET status = 'corrected' WHERE has_errors = true")


def downgrade() -> None:
    with op.batch_alter_table("grammar_feedback") as batch_op:
        batch_op.drop_column("status")
