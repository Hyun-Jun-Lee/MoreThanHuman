import json

import pytest

from domains.search.schemas import TopicPrepQuality, TopicPrepResult
from scripts import probe_topic_prep
from shared.language import LearningLanguageContext


class FakeService:
    def __init__(self):
        self.calls = 0

    async def prepare_topic(self, topic, language_context=None):
        self.calls += 1
        print("diagnostic log")
        return TopicPrepResult(
            ready=False,
            search_required=True,
            language=language_context,
            quality=TopicPrepQuality(
                is_sufficient=False, source_count=0, has_enough_sources=False,
                relevance=False, freshness=False, specificity=False,
            ),
            failure_reason="SEARCH_NO_RESULTS",
        )


@pytest.mark.asyncio
async def test_probe_repeats_and_keeps_stdout_machine_readable(monkeypatch, capsys):
    service = FakeService()

    class Client:
        async def __aenter__(self):
            return self

        async def __aexit__(self, *_args):
            return None

    monkeypatch.setattr(probe_topic_prep, "create_http_client", lambda _settings: Client())
    monkeypatch.setattr(probe_topic_prep, "get_settings", lambda: object())
    monkeypatch.setattr(probe_topic_prep, "SearchService", lambda http_client: service)

    status = await probe_topic_prep.run("최근 KBO 경기", LearningLanguageContext(), 3)

    captured = capsys.readouterr()
    payload = json.loads(captured.out)
    assert status == 1
    assert service.calls == 3
    assert payload["topic"] == "최근 KBO 경기"
    assert [item["run"] for item in payload["runs"]] == [1, 2, 3]
    assert all(item["data"]["failure_reason"] == "SEARCH_NO_RESULTS" for item in payload["runs"])
    assert all(item["duration_ms"] >= 0 for item in payload["runs"])
    assert captured.err.count("diagnostic log") == 3


@pytest.mark.asyncio
async def test_probe_continues_after_one_unexpected_failure():
    class FlakyService(FakeService):
        async def prepare_topic(self, topic, language_context=None):
            if self.calls == 0:
                self.calls += 1
                raise RuntimeError("private upstream response")
            return await super().prepare_topic(topic, language_context=language_context)

    payload = await probe_topic_prep.collect_runs(
        FlakyService(), "recent KBO result", LearningLanguageContext(), 2,
    )

    assert payload["runs"][0]["error"] == {
        "code": "UNEXPECTED_ERROR", "type": "RuntimeError",
    }
    assert "private upstream response" not in json.dumps(payload)
    assert payload["runs"][1]["data"]["failure_reason"] == "SEARCH_NO_RESULTS"


def test_probe_rejects_invalid_arguments_before_network_access():
    with pytest.raises(SystemExit, match="2"):
        probe_topic_prep.main(["면접", "--runs", "0"])
    with pytest.raises(SystemExit, match="2"):
        probe_topic_prep.main(["면접", "--native", "en", "--target", "en"])
