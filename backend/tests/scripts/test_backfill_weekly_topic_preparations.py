import json

import pytest
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

from database import Base
from domains.conversation.topic_repository import WeeklyTopicRepository
from domains.llm.schemas import LLMResponse
from scripts import backfill_weekly_topic_preparations as cli


def _card():
    return {"summary": "좋아하는 일상 경험을 이야기해요", "directions": [
        {
            "direction": direction, "title": f"대화 방향 {index}",
            "description": f"일상 경험을 나누는 방향 {index}",
            "first_questions": [f"What did you enjoy about activity {index} on day {number}?" for number in range(3)],
            "first_question_translations": [f"활동 {index}의 {number}번째 날에 무엇이 좋았나요?" for number in range(3)],
        }
        for index, direction in enumerate(("CASUAL_CHAT", "DEBATE", "EXPLANATION_PRACTICE"))
    ]}


@pytest.mark.asyncio
async def test_backfill_updates_only_missing_active_topics_and_is_repeatable(tmp_path, monkeypatch, capsys):
    engine = create_engine(f"sqlite:///{tmp_path / 'topics.db'}")
    Base.metadata.create_all(engine)
    sessions = sessionmaker(bind=engine)
    with sessions() as db:
        repository = WeeklyTopicRepository(db)
        older = repository.publish("ko", "en", "2026-09-28", [
            ("주말에 즐긴 활동 이야기", "What did you do last weekend?"),
            ("좋아하는 음식 이야기", "What food do you enjoy?"),
        ])
        newer = repository.publish("ko", "en", "2026-10-05", [
            ("친구와 여행한 경험 이야기", "Where did you travel?"),
        ])
        repository.archive(older[1].id)
        newer[0].first_question = None
        db.commit()
        expected_ids = {older[0].id, newer[0].id}

    class Client:
        async def __aenter__(self):
            return self

        async def __aexit__(self, *_args):
            return None

    class Provider:
        calls = 0

        async def chat_completion(self, _request):
            self.calls += 1
            return LLMResponse(content=json.dumps(
                _card() if self.calls % 2 else {"approved_indices": [0]}
            ))

    provider = Provider()
    monkeypatch.setattr(cli, "SessionLocal", sessions)
    monkeypatch.setattr(cli, "get_settings", lambda: object())
    monkeypatch.setattr(cli, "create_http_client", lambda _settings: Client())
    monkeypatch.setattr(
        "domains.conversation.topic_generation_service.LLMProviderFactory.create_provider",
        lambda **_: provider,
    )

    assert await cli.run("ko-en", dry_run=True) == 0
    assert json.loads(capsys.readouterr().out)[0]["pending"] == 2
    assert provider.calls == 0
    assert await cli.run("ko-en") == 0
    assert json.loads(capsys.readouterr().out)[0]["updated"] == 2
    with sessions() as db:
        rows = WeeklyTopicRepository(db).missing_preparation("ko", "en")
        assert rows == []
        for topic_id in expected_ids:
            topic = WeeklyTopicRepository(db).available(topic_id, "ko", "en")
            assert topic.prep_card["summary"]
            assert topic.first_question == _card()["directions"][0]["first_questions"][0]
    assert await cli.run("ko-en") == 0
    assert json.loads(capsys.readouterr().out)[0]["updated"] == 0
    assert provider.calls == 4
    engine.dispose()
