"""주제 준비 비즈니스 로직을 앱 없이 반복 실행하고 JSON으로 출력해요.

예: uv run python -m scripts.probe_topic_prep "최근 KBO 경기 결과" --runs 3
"""

import argparse
import asyncio
import json
import sys
from contextlib import redirect_stdout
from time import perf_counter

from pydantic import ValidationError

from config import get_settings
from domains.search.schemas import TopicPrepRequest
from domains.search.service import SearchService
from shared.http_clients import create_http_client
from shared.language import LanguageCode, LearningLanguageContext


async def collect_runs(
    service: SearchService,
    topic: str,
    language_context: LearningLanguageContext,
    runs: int,
) -> dict:
    """각 실행의 전체 API 데이터와 소요 시간을 수집해요."""
    results = []
    for number in range(1, runs + 1):
        started = perf_counter()
        try:
            # SearchService의 구조화 진단 로그는 stdout을 사용해요.
            # CLI의 stdout에는 최종 JSON 한 개만 남겨요.
            with redirect_stdout(sys.stderr):
                result = await service.prepare_topic(topic, language_context=language_context)
            entry = {"run": number, "duration_ms": round((perf_counter() - started) * 1000, 1),
                     "data": result.model_dump(mode="json")}
        except Exception as error:
            entry = {"run": number, "duration_ms": round((perf_counter() - started) * 1000, 1),
                     "error": {"code": "UNEXPECTED_ERROR", "type": type(error).__name__}}
        results.append(entry)

    return {
        "topic": topic,
        "language": language_context.model_dump(mode="json"),
        "runs": results,
    }


async def run(topic: str, language_context: LearningLanguageContext, runs: int) -> int:
    async with create_http_client(get_settings()) as client:
        payload = await collect_runs(SearchService(http_client=client), topic, language_context, runs)
    print(json.dumps(payload, ensure_ascii=False, separators=(",", ":")))
    return int(any("error" in item or not item["data"]["ready"] for item in payload["runs"]))


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("topic", help="준비할 대화 주제 (2~200자)")
    parser.add_argument("--runs", type=int, default=1, help="같은 주제의 반복 실행 횟수 (기본 1)")
    parser.add_argument("--native", choices=[code.value for code in LanguageCode], default="ko")
    parser.add_argument("--target", choices=[code.value for code in LanguageCode], default="en")
    parser.add_argument("--feedback", choices=[code.value for code in LanguageCode],
                        help="실패 안내 언어 (기본 모국어)")
    args = parser.parse_args(argv)
    topic = args.topic.strip()
    if args.runs < 1:
        parser.error("--runs는 1 이상이어야 해요")
    try:
        topic = TopicPrepRequest(topic=topic).topic
        language_context = LearningLanguageContext(
            native_language=args.native,
            target_language=args.target,
            feedback_language=args.feedback or args.native,
        )
    except ValidationError as error:
        parser.error(str(error))
    return asyncio.run(run(topic, language_context, args.runs))


if __name__ == "__main__":
    raise SystemExit(main())
