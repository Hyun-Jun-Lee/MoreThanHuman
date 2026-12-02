"""
Conversation 도메인 Pydantic 스키마 정의
"""
from datetime import datetime
from typing import Generic, TypeVar, Literal
from uuid import UUID

from pydantic import BaseModel, Field

from domains.conversation.enums import (
    ConversationStatus,
    ConversationType,
    FreeChatConversationDirection,
    MessageRole,
)
from domains.voice.schemas import VoiceAudioError, VoiceAudioResponse, VoiceInputMode
from shared.language import LearningLanguageContext

SchemaType = TypeVar("SchemaType")


class ReadRepliesRequest(BaseModel):
    message_ids: list[UUID] = Field(min_length=1, max_length=100)


class UnreadReplies(BaseModel):
    unread_count: int = Field(ge=0, description="AI replies awaiting a later user response, regardless of read status")


class StartFreeChatRequest(BaseModel):
    """자유 대화 시작 요청"""

    tts_accent: Literal["us", "gb", "au"] | None = None
    first_message: str
    search_context: str | None = None
    topic: str | None = None
    conversation_direction: FreeChatConversationDirection | None = None
    selected_question: str | None = None
    custom_focus: str | None = Field(default=None, min_length=2, max_length=200)


class StartRoleplayRequest(BaseModel):
    """롤플레이 대화 시작 요청"""

    tts_accent: Literal["us", "gb", "au"] | None = None
    role_character: str
    search_context: str | None = None
    include_audio_response: bool = False


class StartSuggestedFreeChatRequest(BaseModel):
    tts_accent: Literal["us", "gb", "au"] | None = None
    topic_id: UUID
    start_request_id: UUID
    include_audio_response: bool = False


class SuggestedFreeChatResponse(BaseModel):
    conversation_id: UUID
    assistant_message_id: UUID
    tts_accent: Literal["us", "gb", "au"] = "us"
    conversation_type: ConversationType
    language: LearningLanguageContext
    response: str
    audio: VoiceAudioResponse | None = None
    audio_error: VoiceAudioError | None = None


class WeeklyTopicItem(BaseModel):
    id: UUID
    text: str


class WeeklyTopicsResponse(BaseModel):
    week_start: str | None
    topics: list[WeeklyTopicItem]


class SendMessageRequest(BaseModel):
    """메시지 전송 요청"""

    message: str


class UpdateTitleRequest(BaseModel):
    """대화 제목 수정 요청"""

    title: str


class ConversationAccess(BaseModel):
    enabled: bool
    can_create: bool
    used_slots: int
    slot_limit: int | None
    remaining_slots: int | None
    locked_count: int = 0
    plan: str = "free"
    turn_scope: str = "conversation"
    remaining_turns: int | None = None
    trial_turns: int = 0
    paid_turns: int = 0
    limit_action: str = "upgrade"


class ConversationTurnAccess(BaseModel):
    enabled: bool
    user_turns: int
    turn_limit: int | None
    can_send: bool
    locked: bool = False
    turn_scope: str = "conversation"
    remaining_turns: int | None = None
    limit_action: str = "upgrade"


class Conversation(BaseModel):
    """대화 스키마"""

    id: UUID
    title: str | None = None
    tts_accent: Literal["us", "gb", "au"] = "us"
    conversation_type: ConversationType
    role_character: str | None = None
    language: LearningLanguageContext = Field(default_factory=LearningLanguageContext)
    message_count: int
    status: ConversationStatus
    locked: bool = False
    has_unread_reply: bool = Field(default=False, description="Whether an AI reply awaits a later user response")
    created_at: datetime
    updated_at: datetime

    class Config:
        from_attributes = True


class Message(BaseModel):
    """메시지 스키마"""

    id: UUID
    conversation_id: UUID
    role: MessageRole
    content: str
    created_at: datetime
    grammar_feedback: dict | None = None  # GrammarFeedback relationship
    audio_available: bool = False

    class Config:
        from_attributes = True


class ConversationResponse(BaseModel):
    """대화 시작 응답"""

    conversation_id: UUID
    message_id: UUID  # 사용자 메시지 ID (SSE 연결용)
    tts_accent: Literal["us", "gb", "au"] = "us"
    conversation_type: ConversationType
    role_character: str | None = None
    language: LearningLanguageContext = Field(default_factory=LearningLanguageContext)
    response: str
    grammar_feedback: dict | None = None


class MessageResponse(BaseModel):
    """메시지 응답"""

    message_id: UUID
    response: str
    grammar_feedback: dict | None = None
    turn_count: int


class MultimodalConversationResponse(ConversationResponse):
    """멀티모달 대화 시작 응답"""

    input_mode: VoiceInputMode = VoiceInputMode.TEXT
    transcript: str | None = None
    audio: VoiceAudioResponse | None = None
    audio_error: VoiceAudioError | None = None


class MultimodalMessageResponse(MessageResponse):
    """멀티모달 메시지 응답"""

    input_mode: VoiceInputMode = VoiceInputMode.TEXT
    transcript: str | None = None
    audio: VoiceAudioResponse | None = None
    audio_error: VoiceAudioError | None = None


class Pagination(BaseModel):
    """offset 기반 페이지 메타"""

    limit: int
    offset: int
    total_count: int
    has_more: bool
    next_offset: int


class PaginatedResponse(BaseModel, Generic[SchemaType]):
    """results/pagination 구조"""

    results: list[SchemaType]
    pagination: Pagination


class PaginatedConversations(PaginatedResponse[Conversation]):
    """대화 목록 페이지 응답"""


class PaginatedMessages(PaginatedResponse[Message]):
    """메시지 목록 페이지 응답"""
