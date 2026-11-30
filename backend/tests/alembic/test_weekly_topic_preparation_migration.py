import importlib.util
from pathlib import Path

import sqlalchemy as sa
from alembic.migration import MigrationContext
from alembic.operations import Operations


def test_preparation_migration_keeps_existing_topics_without_card():
    path = Path(__file__).parents[2] / "alembic/versions/20261130_0001_weekly_topic_preparation.py"
    spec = importlib.util.spec_from_file_location("weekly_topic_preparation_migration", path)
    migration = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(migration)
    assert migration.down_revision == "20261128_0001"
    engine = sa.create_engine("sqlite://")
    with engine.begin() as connection:
        connection.exec_driver_sql("CREATE TABLE weekly_topics (id TEXT PRIMARY KEY, text TEXT, first_question TEXT)")
        connection.exec_driver_sql("INSERT INTO weekly_topics VALUES ('old', 'Old topic', 'What happened?')")
        with Operations.context(MigrationContext.configure(connection)):
            migration.upgrade()
            assert connection.exec_driver_sql(
                "SELECT text, first_question, prep_card FROM weekly_topics WHERE id = 'old'"
            ).one() == ("Old topic", "What happened?", None)
            migration.downgrade()
        assert "prep_card" not in {
            column["name"] for column in sa.inspect(connection).get_columns("weekly_topics")
        }
    engine.dispose()
