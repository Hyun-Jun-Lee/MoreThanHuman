"""관리자 전용 콘텐츠 조회와 검증된 수정·보관."""

import hashlib
import json
from datetime import datetime

from sqlalchemy.orm import Session

from domains.conversation.models import WeeklyTopicBatchModel, WeeklyTopicModel
from domains.conversation.topic_preparation import validate_prepared_card
from domains.language_snacks.models import LanguageSnackModel
from domains.language_snacks.repository import LanguageSnackRepository
from domains.language_snacks.schemas import LanguageSnackCreate


class CatalogConflict(Exception):
    pass


def _version(*values: object) -> str:
    encoded = json.dumps(values, ensure_ascii=False, sort_keys=True, default=str)
    return hashlib.sha256(encoded.encode("utf-8")).hexdigest()


def topic_version(row: WeeklyTopicModel) -> str:
    return _version(row.text, row.first_question, row.prep_card, row.archived_at)


def snack_version(row: LanguageSnackModel) -> str:
    return _version(row.knowledge_summary, row.payload, row.status, row.updated_at)


def _uses_language(value: str, language: str) -> bool:
    has_korean = any("가" <= char <= "힣" for char in value)
    has_english = any("a" <= char.lower() <= "z" for char in value)
    return has_korean if language == "ko" else has_english and not has_korean


def list_topics(db: Session, *, native_language: str | None, target_language: str | None,
                archived: bool | None, limit: int, offset: int) -> dict:
    query = db.query(WeeklyTopicModel).join(WeeklyTopicBatchModel)
    if native_language:
        query = query.filter(WeeklyTopicBatchModel.native_language == native_language)
    if target_language:
        query = query.filter(WeeklyTopicBatchModel.target_language == target_language)
    if archived is not None:
        query = query.filter(WeeklyTopicModel.archived_at.isnot(None) if archived
                             else WeeklyTopicModel.archived_at.is_(None))
    total = query.count()
    rows = query.order_by(WeeklyTopicBatchModel.week_start.desc(),
                          WeeklyTopicBatchModel.published_at.desc(),
                          WeeklyTopicModel.position, WeeklyTopicModel.id).offset(offset).limit(limit).all()
    return {"results": [{
        "id": row.id, "text": row.text,
        "native_language": row.batch.native_language,
        "target_language": row.batch.target_language,
        "week_start": row.batch.week_start,
        "published_at": row.batch.published_at,
        "first_question": row.first_question,
        "prep_card": row.prep_card,
        "has_preparation": row.prep_card is not None,
        "archived_at": row.archived_at,
        "version": topic_version(row),
        "app_visible": row.archived_at is None and bool(row.first_question and row.first_question.strip()),
    } for row in rows], "total_count": total, "limit": limit, "offset": offset}


def list_snacks(db: Session, *, content_language: str | None, content_type: str | None,
                status: str | None, limit: int, offset: int) -> dict:
    query = db.query(LanguageSnackModel)
    if content_language:
        query = query.filter(LanguageSnackModel.content_language == content_language)
    if content_type:
        query = query.filter(LanguageSnackModel.content_type == content_type)
    if status:
        query = query.filter(LanguageSnackModel.status == status)
    total = query.count()
    rows = query.order_by(LanguageSnackModel.created_at.desc(), LanguageSnackModel.id.desc()).offset(offset).limit(limit).all()
    return {"results": [{
        "id": row.id, "content_type": row.content_type,
        "content_language": row.content_language,
        "explanation_language": row.explanation_language,
        "status": row.status, "knowledge_summary": row.knowledge_summary,
        "payload": row.payload, "published_at": row.published_at,
        "created_at": row.created_at,
        "version": snack_version(row),
    } for row in rows], "total_count": total, "limit": limit, "offset": offset}


def update_topic(db: Session, topic_id: str, *, expected_version: str, text: str,
                 first_question: str | None, prep_card: dict | None) -> dict | None:
    try:
        row = db.query(WeeklyTopicModel).filter_by(id=topic_id).with_for_update().one_or_none()
        if row is None:
            return None
        if topic_version(row) != expected_version or row.archived_at is not None:
            raise CatalogConflict("주제가 변경되었어요. 목록을 다시 불러와 주세요.")
        clean_text = " ".join(text.split())
        if (not 8 <= len(clean_text) <= 90
                or not _uses_language(clean_text, row.batch.native_language)
                or any(token in clean_text for token in ("http://", "https://", "@", "#"))):
            raise ValueError("주제는 모국어로 된 8~90자 문장으로 입력해 주세요.")
        if prep_card is not None:
            if clean_text != row.text and prep_card == row.prep_card:
                raise ValueError("주제 문구를 바꾸려면 준비 카드도 함께 수정해 주세요.")
            card = validate_prepared_card(prep_card, row.batch.native_language, row.batch.target_language)
            question = card["directions"][0]["first_questions"][0]
        else:
            if row.prep_card is not None:
                raise ValueError("준비된 주제의 카드는 제거할 수 없어요.")
            question = " ".join((first_question or "").split())
            minimum = 8 if row.batch.target_language == "ko" else 12
            if (not minimum <= len(question) <= 180
                    or not question.endswith(("?", "？"))
                    or not _uses_language(question, row.batch.target_language)
                    or any(token in question for token in ("http://", "https://", "@", "#"))):
                raise ValueError("첫 질문은 학습 언어의 완전한 질문으로 입력해 주세요.")
            card = None
        row.text = clean_text
        row.first_question = question
        row.prep_card = card
        db.commit()
        return {"id": row.id, "version": topic_version(row)}
    except Exception:
        db.rollback()
        raise


def archive_topic(db: Session, topic_id: str, *, expected_version: str) -> dict | None:
    try:
        row = db.query(WeeklyTopicModel).filter_by(id=topic_id).with_for_update().one_or_none()
        if row is None:
            return None
        if topic_version(row) != expected_version or row.archived_at is not None:
            raise CatalogConflict("주제가 변경되었어요. 목록을 다시 불러와 주세요.")
        row.archived_at = datetime.utcnow()
        db.commit()
        return {"id": row.id, "archived_at": row.archived_at}
    except Exception:
        db.rollback()
        raise


def update_snack(db: Session, snack_id: str, *, expected_version: str,
                 knowledge_summary: str, payload: dict) -> dict | None:
    repository = LanguageSnackRepository(db)
    with repository.locked():
        try:
            row = db.query(LanguageSnackModel).filter_by(id=snack_id).with_for_update().one_or_none()
            if row is None:
                return None
            if snack_version(row) != expected_version or row.status not in {"published", "draft"}:
                raise CatalogConflict("스낵이 변경되었어요. 목록을 다시 불러와 주세요.")
            validated = LanguageSnackCreate.model_validate({
                "content_type": row.content_type, "content_language": row.content_language,
                "identity": row.identity, "knowledge_summary": knowledge_summary,
                "schema_version": row.schema_version,
                "explanation_language": row.explanation_language, "payload": payload,
            })
            row.knowledge_summary = validated.knowledge_summary
            row.payload = validated.payload
            repository.save(row)
            return {"id": row.id, "version": snack_version(row)}
        except Exception:
            db.rollback()
            raise


def archive_snack(db: Session, snack_id: str, *, expected_version: str) -> dict | None:
    repository = LanguageSnackRepository(db)
    with repository.locked():
        try:
            row = db.query(LanguageSnackModel).filter_by(id=snack_id).with_for_update().one_or_none()
            if row is None:
                return None
            if snack_version(row) != expected_version or row.status not in {"published", "draft"}:
                raise CatalogConflict("스낵이 변경되었어요. 목록을 다시 불러와 주세요.")
            row.status = "archived"
            repository.save(row)
            return {"id": row.id, "status": row.status}
        except Exception:
            db.rollback()
            raise
