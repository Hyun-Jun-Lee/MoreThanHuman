"""인증된 사용자의 주간 추천 목록."""

from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from database import get_db
from domains.auth.dependencies import get_current_ai_profile, get_current_profile
from domains.auth.models import ProfileModel
from domains.conversation.schemas import WeeklyTopicItem, WeeklyTopicsResponse
from domains.conversation.topic_repository import WeeklyTopicRepository
from domains.conversation.topic_preparation import validate_prepared_card
from shared.types import SuccessResponse

router = APIRouter(prefix="/api/conversation-topics", tags=["conversation-topics"])


@router.get("/weekly/", response_model=SuccessResponse[WeeklyTopicsResponse])
def weekly_topics(
    current_user: ProfileModel = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    language = current_user.language
    topics = WeeklyTopicRepository(db).random_topics(
        language.native_language.value, language.target_language.value
    )
    return SuccessResponse(data=WeeklyTopicsResponse(
        week_start=None,
        topics=[WeeklyTopicItem(id=topic.id, text=topic.text) for topic in topics],
    ))


@router.get("/weekly/{topic_id}/prep/", response_model=SuccessResponse[dict])
def prepared_weekly_topic(
    topic_id: UUID,
    current_user: ProfileModel = Depends(get_current_ai_profile),
    db: Session = Depends(get_db),
):
    """발행 시 검증된 준비 카드를 현재 학습 언어쌍에 맞춰 반환해요."""
    language = current_user.language
    topic = WeeklyTopicRepository(db).available(
        str(topic_id), language.native_language.value, language.target_language.value
    )
    if topic is None or topic.prep_card is None:
        raise HTTPException(status_code=404, detail="준비된 추천 주제를 찾을 수 없어요")
    try:
        card = validate_prepared_card(
            topic.prep_card, language.native_language.value, language.target_language.value
        )
    except ValueError as error:
        raise HTTPException(status_code=404, detail="준비된 추천 주제를 찾을 수 없어요") from error
    language_data = language.model_dump(mode="json")
    quality = {
        "is_sufficient": True, "source_count": 0, "has_enough_sources": False,
        "relevance": True, "freshness": True, "specificity": True,
        "reason": None, "retry_suggestion": None,
    }
    return SuccessResponse(data={
        "ready": True, "search_required": False, "language": language_data,
        "card": {
            "topic": topic.text, "language": language_data,
            "summary": card["summary"], "directions": card["directions"],
            "sources": [], "quality": quality,
            "timestamp": topic.batch.published_at.isoformat(),
        },
        "quality": quality, "retry_guidance": None, "example_topics": [],
    })
