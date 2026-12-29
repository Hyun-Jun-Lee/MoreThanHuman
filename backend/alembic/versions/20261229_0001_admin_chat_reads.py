"""관리자 채팅 본문 열람 기록."""
from alembic import op
import sqlalchemy as sa

revision = "20261229_0001"
down_revision = "20261206_0001"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table("admin_chat_reads",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("reader", sa.String(128), nullable=False),
        sa.Column("user_id", sa.String(36), nullable=False),
        sa.Column("conversation_id", sa.String(36), nullable=False),
        sa.Column("viewed_at", sa.DateTime(), nullable=False))
    if op.get_bind().dialect.name == "postgresql":
        op.execute("ALTER TABLE admin_chat_reads ENABLE ROW LEVEL SECURITY")
        op.execute("REVOKE ALL ON admin_chat_reads FROM PUBLIC")
        for role in ("anon", "authenticated", "service_role"):
            op.execute(f"""DO $$ BEGIN IF EXISTS (SELECT FROM pg_roles WHERE rolname = '{role}')
                THEN REVOKE ALL ON admin_chat_reads FROM {role}; END IF; END $$""")


def downgrade():
    op.drop_table("admin_chat_reads")
