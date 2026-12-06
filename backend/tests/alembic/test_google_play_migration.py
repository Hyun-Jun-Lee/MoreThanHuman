import importlib.util
from pathlib import Path

import sqlalchemy as sa
from alembic.migration import MigrationContext
from alembic.operations import Operations


def test_google_upgrade_preserves_apple_delivery_and_credit():
    path = Path(__file__).parents[2] / 'alembic/versions/20261202_0001_google_play_billing.py'
    spec = importlib.util.spec_from_file_location('google_migration', path)
    migration = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(migration)
    engine = sa.create_engine('sqlite://')
    with engine.begin() as conn:
        conn.exec_driver_sql('CREATE TABLE profiles (id VARCHAR(36) PRIMARY KEY)')
        conn.exec_driver_sql('CREATE TABLE purchase_deliveries (transaction_id VARCHAR(128) PRIMARY KEY, quantity INTEGER)')
        conn.exec_driver_sql("INSERT INTO purchase_deliveries VALUES ('apple-original', 5)")
        conn.exec_driver_sql("CREATE TABLE credit_lots (id VARCHAR(36) PRIMARY KEY, source VARCHAR(16), quantity INTEGER, CONSTRAINT ck_credit_source CHECK (source IN ('trial','apple','manual')))")
        conn.exec_driver_sql("INSERT INTO credit_lots VALUES ('lot', 'apple', 5)")
        with Operations.context(MigrationContext.configure(conn)):
            migration.upgrade()
        assert conn.exec_driver_sql('SELECT transaction_id, provider, quantity FROM purchase_deliveries').one() == ('apple-original', 'apple', 5)
        assert conn.exec_driver_sql('SELECT source, quantity FROM credit_lots').one() == ('apple', 5)
        conn.exec_driver_sql("INSERT INTO credit_lots VALUES ('play', 'google', 10)")
        conn.exec_driver_sql("DELETE FROM credit_lots WHERE source='google'")
        with Operations.context(MigrationContext.configure(conn)):
            migration.downgrade()
        assert conn.exec_driver_sql('SELECT quantity FROM credit_lots').scalar() == 5
