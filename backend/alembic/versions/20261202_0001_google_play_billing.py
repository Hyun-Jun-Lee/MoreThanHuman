"""Google Play 소비성 구매와 소비 재시도 원장을 추가해요."""
from alembic import op
import sqlalchemy as sa

revision = '20261202_0001'
down_revision = '20261130_0001'
branch_labels = None
depends_on = None


def upgrade():
    op.add_column('purchase_deliveries', sa.Column('provider', sa.String(16), nullable=False, server_default='apple'))
    with op.batch_alter_table('credit_lots') as batch:
        batch.drop_constraint('ck_credit_source', type_='check')
        batch.create_check_constraint('ck_credit_source', "source IN ('trial', 'apple', 'google', 'manual')")
    op.create_table('google_purchase_accounts',
        sa.Column('account_id', sa.String(64), primary_key=True),
        sa.Column('user_id', sa.String(36), sa.ForeignKey('profiles.id', ondelete='CASCADE'), nullable=False),
        sa.Column('key_version', sa.String(64), nullable=False),
        sa.UniqueConstraint('user_id', 'key_version', name='uq_google_account_version'))
    op.create_index('ix_google_purchase_accounts_user_id', 'google_purchase_accounts', ['user_id'])
    op.create_table('google_purchase_jobs',
        sa.Column('transaction_id', sa.String(128), primary_key=True),
        sa.Column('user_id', sa.String(36)),
        sa.Column('product_id', sa.String(128), nullable=False),
        sa.Column('encrypted_token', sa.Text()),
        sa.Column('key_version', sa.String(64), nullable=False),
        sa.Column('status', sa.String(16), nullable=False),
        sa.Column('attempts', sa.Integer(), nullable=False),
        sa.Column('next_attempt_at', sa.DateTime(), nullable=False),
        sa.Column('updated_at', sa.DateTime(), nullable=False))
    op.create_index('ix_google_purchase_jobs_user_id', 'google_purchase_jobs', ['user_id'])
    op.create_table('billing_cursors',
        sa.Column('name', sa.String(64), primary_key=True),
        sa.Column('completed_at', sa.DateTime(), nullable=False))


def downgrade():
    # Play 거래 도입 이후 원장을 삭제하는 downgrade는 허용하지 않아요.
    connection = op.get_bind()
    for table in ['google_purchase_jobs', 'google_purchase_accounts']:
        if connection.execute(sa.text(f'SELECT COUNT(*) FROM {table}')).scalar():
            raise RuntimeError('Google Play data exists; disable new purchases instead of downgrading')
    if connection.execute(sa.text("SELECT COUNT(*) FROM purchase_deliveries WHERE provider='google'")).scalar():
        raise RuntimeError('Google Play deliveries exist')
    op.drop_table('billing_cursors')
    op.drop_table('google_purchase_jobs')
    op.drop_table('google_purchase_accounts')
    with op.batch_alter_table('credit_lots') as batch:
        batch.drop_constraint('ck_credit_source', type_='check')
        batch.create_check_constraint('ck_credit_source', "source IN ('trial', 'apple', 'manual')")
    op.drop_column('purchase_deliveries', 'provider')
