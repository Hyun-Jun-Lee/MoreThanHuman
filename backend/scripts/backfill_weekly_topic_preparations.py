"""기존 발행 주제의 준비 카드를 채워요. python -m scripts.backfill_weekly_topic_preparations"""

import argparse
import asyncio
import json
from collections import Counter

from config import get_settings
from database import SessionLocal
from domains.conversation.topic_generation_service import TopicPublicationError, WeeklyTopicGenerator
from domains.conversation.topic_repository import WeeklyTopicRepository
from shared.http_clients import create_http_client


PAIRS = {"ko-en": ("ko", "en"), "en-ko": ("en", "ko")}


async def run(pair: str = "all", *, limit: int | None = None, dry_run: bool = False) -> int:
    results = []
    async with create_http_client(get_settings()) as client:
        for key in PAIRS if pair == "all" else (pair,):
            native, target = PAIRS[key]
            try:
                with SessionLocal() as db:
                    topic_ids = WeeklyTopicRepository(db).missing_preparation(native, target, limit=limit)
            except Exception:
                results.append({"pair": key, "status": "failed", "error": "database_unavailable"})
                continue
            counts: Counter[str] = Counter()
            if dry_run:
                results.append({"pair": key, "status": "dry_run", "pending": len(topic_ids)})
                continue
            for topic_id in topic_ids:
                try:
                    with SessionLocal() as db:
                        repository = WeeklyTopicRepository(db)
                        topic = repository.available(topic_id, native, target)
                        if topic is None or topic.prep_card is not None:
                            counts["skipped"] += 1
                            continue
                        original_text, first_question = topic.text, topic.first_question
                    generator = WeeklyTopicGenerator(repository, client)
                    card = await generator.prepare_card(original_text, first_question, native, target)
                    await generator.review_prepared([(original_text, first_question, card)])
                    with SessionLocal() as db:
                        saved = WeeklyTopicRepository(db).save_preparation(topic_id, original_text, card)
                    counts["updated" if saved else "skipped"] += 1
                except TopicPublicationError as error:
                    counts[error.code] += 1
                except Exception:
                    counts["database_or_generation_failed"] += 1
            errors = {name: count for name, count in counts.items() if name not in ("updated", "skipped")}
            results.append({
                "pair": key, "status": "completed" if not errors else "partial_failure",
                "pending": len(topic_ids), "updated": counts["updated"], "skipped": counts["skipped"],
                "errors": errors,
            })
    print(json.dumps(results, ensure_ascii=False))
    return 1 if any(result["status"] in ("failed", "partial_failure") for result in results) else 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pair", choices=(*PAIRS, "all"), default="all")
    parser.add_argument("--limit", type=int, help="maximum number of topics per language pair")
    parser.add_argument("--dry-run", action="store_true", help="count eligible topics without LLM calls or writes")
    args = parser.parse_args()
    if args.limit is not None and args.limit < 1:
        parser.error("--limit must be positive")
    return asyncio.run(run(args.pair, limit=args.limit, dry_run=args.dry_run))


if __name__ == "__main__":
    raise SystemExit(main())
