"""주간 공통 주제의 발행과 조회."""

from datetime import date, datetime
from uuid import uuid4

from sqlalchemy import func
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from domains.conversation.models import WeeklyTopicBatchModel, WeeklyTopicModel


class WeeklyTopicRepository:
    def __init__(self, db: Session):
        self.db = db

    def latest(self, native: str, target: str) -> tuple[date | None, list[WeeklyTopicModel]]:
        batch = (
            self.db.query(WeeklyTopicBatchModel)
            .join(WeeklyTopicModel)
            .filter(
                WeeklyTopicBatchModel.native_language == native,
                WeeklyTopicBatchModel.target_language == target,
                WeeklyTopicModel.archived_at.is_(None),
            )
            .order_by(WeeklyTopicBatchModel.week_start.desc())
            .first()
        )
        if batch is None:
            return None, []
        topics = (
            self.db.query(WeeklyTopicModel)
            .filter_by(batch_id=batch.id, archived_at=None)
            .order_by(WeeklyTopicModel.position)
            .all()
        )
        return batch.week_start, topics

    def random_topics(self, native: str, target: str) -> list[WeeklyTopicModel]:
        """전체 발행 주차에서 시작 가능한 주제를 중복 없이 무작위 조회해요."""
        return (
            self.db.query(WeeklyTopicModel)
            .join(WeeklyTopicBatchModel)
            .filter(
                WeeklyTopicBatchModel.native_language == native,
                WeeklyTopicBatchModel.target_language == target,
                WeeklyTopicModel.archived_at.is_(None),
                WeeklyTopicModel.first_question.isnot(None),
                func.trim(WeeklyTopicModel.first_question) != "",
            )
            .order_by(func.random())
            .limit(8)
            .all()
        )

    def available(self, topic_id: str, native: str, target: str) -> WeeklyTopicModel | None:
        return (
            self.db.query(WeeklyTopicModel)
            .join(WeeklyTopicBatchModel)
            .filter(
                WeeklyTopicModel.id == topic_id,
                WeeklyTopicModel.archived_at.is_(None),
                WeeklyTopicBatchModel.native_language == native,
                WeeklyTopicBatchModel.target_language == target,
            )
            .one_or_none()
        )

    def missing_preparation(self, native: str, target: str, *, limit: int | None = None) -> list[str]:
        """모든 발행 주차에서 보관되지 않은 미준비 주제 ID를 가져와요."""
        query = (
            self.db.query(WeeklyTopicModel.id)
            .join(WeeklyTopicBatchModel)
            .filter(
                WeeklyTopicBatchModel.native_language == native,
                WeeklyTopicBatchModel.target_language == target,
                WeeklyTopicModel.archived_at.is_(None),
                WeeklyTopicModel.prep_card.is_(None),
            )
            .order_by(WeeklyTopicBatchModel.week_start, WeeklyTopicModel.position)
        )
        if limit is not None:
            query = query.limit(limit)
        return [topic_id for (topic_id,) in query.all()]

    def save_preparation(self, topic_id: str, original_text: str, card: dict) -> bool:
        """문구가 그대로인 활성 주제에만 준비 카드를 원자적으로 저장해요."""
        question = card["directions"][0]["first_questions"][0]
        try:
            changed = (
                self.db.query(WeeklyTopicModel)
                .filter(
                    WeeklyTopicModel.id == topic_id,
                    WeeklyTopicModel.text == original_text,
                    WeeklyTopicModel.archived_at.is_(None),
                    WeeklyTopicModel.prep_card.is_(None),
                )
                .update({
                    WeeklyTopicModel.prep_card: card,
                    WeeklyTopicModel.first_question: question,
                }, synchronize_session=False)
            )
            self.db.commit()
            return changed == 1
        except Exception:
            self.db.rollback()
            raise

    def publish(
        self, native: str, target: str, week_start: str,
        items: list[tuple[str, str] | tuple[str, str, dict]], *, republish: bool = False,
    ) -> list[WeeklyTopicModel]:
        week = date.fromisoformat(week_start)
        existing = self.db.query(WeeklyTopicBatchModel).filter_by(
            native_language=native, target_language=target, week_start=week
        ).one_or_none()
        if existing is not None:
            active = sorted((topic for topic in existing.topics if topic.archived_at is None), key=lambda topic: topic.position)
            if not republish:
                return active
            if len(items) < len(active):
                raise ValueError("not enough topics to preserve existing topic IDs")
            try:
                for index, item in enumerate(items):
                    text, question = item[:2]
                    card = item[2] if len(item) == 3 else None
                    if index < len(active):
                        active[index].text = text
                        active[index].first_question = question
                        active[index].prep_card = card
                        active[index].position = index
                    else:
                        topic = WeeklyTopicModel(
                            id=str(uuid4()), batch_id=existing.id, text=text,
                            first_question=question, prep_card=card, position=index,
                        )
                        self.db.add(topic)
                        active.append(topic)
                existing.published_at = datetime.utcnow()
                self.db.commit()
            except Exception:
                self.db.rollback()
                raise
            return active
        batch = WeeklyTopicBatchModel(
            id=str(uuid4()), native_language=native, target_language=target, week_start=week
        )
        topics = [WeeklyTopicModel(
            id=str(uuid4()), batch=batch, text=item[0], first_question=item[1],
            prep_card=item[2] if len(item) == 3 else None, position=index
        ) for index, item in enumerate(items)]
        try:
            self.db.add(batch)
            self.db.commit()
        except IntegrityError:
            self.db.rollback()
            existing = self.db.query(WeeklyTopicBatchModel).filter_by(
                native_language=native, target_language=target, week_start=week
            ).one()
            return sorted(existing.topics, key=lambda topic: topic.position)
        return topics

    def archive(self, topic_id: str) -> bool:
        topic = self.db.query(WeeklyTopicModel).filter_by(id=topic_id).one_or_none()
        if topic is None:
            return False
        topic.archived_at = datetime.utcnow()
        self.db.commit()
        return True
