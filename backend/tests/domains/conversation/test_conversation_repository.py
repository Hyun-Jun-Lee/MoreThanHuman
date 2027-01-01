from uuid import uuid4
from datetime import datetime, timedelta

import pytest
from sqlalchemy import create_engine, event
from sqlalchemy.orm import sessionmaker

from database import Base
from domains.auth.models import ProfileModel
from domains.conversation.enums import ConversationType, MessageRole
from domains.conversation.models import ConversationModel, MessageModel
from domains.conversation.repository import ConversationRepository
from domains.conversation.service import ConversationService
from shared.exceptions import NotFoundException
from shared.language import LearningLanguageContext


def _repository():
    engine = create_engine("sqlite:///:memory:")
    Base.metadata.create_all(bind=engine)
    session = sessionmaker(bind=engine)()
    return ConversationRepository(session)


def test_prompt_history_keeps_only_six_previous_messages():
    repository = _repository()
    user_id = str(uuid4())
    conversation_id = str(uuid4())
    repository.db.add(ProfileModel(id=user_id, email="history@example.com", name="History"))
    repository.db.add(ConversationModel(
        id=conversation_id, user_id=user_id, conversation_type=ConversationType.FREE_CHAT,
    ))
    start = datetime(2026, 1, 1)
    repository.db.add_all([
        MessageModel(
            id=str(uuid4()), conversation_id=conversation_id,
            role=MessageRole.USER if index % 2 == 0 else MessageRole.ASSISTANT,
            content=str(index), created_at=start + timedelta(seconds=index),
        )
        for index in range(9)
    ])
    repository.db.commit()

    # JSON 경로는 마지막 사용자 입력을 제외하고, 스트림 경로는 이전 메시지만 조회해요.
    json_history = repository.get_recent_messages(conversation_id, 4)[:-1]
    stream_history = repository.get_recent_messages(conversation_id, 3)
    service = ConversationService(repository)
    assert [item["content"] for item in service.prepare_message_history(json_history)] == [
        "2", "3", "4", "5", "6", "7",
    ]
    assert [item["content"] for item in service.prepare_message_history(stream_history)] == [
        "3", "4", "5", "6", "7", "8",
    ]


def test_transcription_prompt_uses_only_immediately_preceding_assistant_turn():
    repository = _repository()
    service = ConversationService(repository)
    owner_id, conversation_id = str(uuid4()), str(uuid4())
    repository.db.add(ProfileModel(id=owner_id, email="voice@example.com", name="Voice"))
    repository.db.add(ConversationModel(
        id=conversation_id, user_id=owner_id, conversation_type=ConversationType.FREE_CHAT,
    ))
    repository.db.commit()
    language, instructions = service.get_transcription_context(conversation_id, owner_id)
    assert language == "en"
    assert "영어 회화를 연습하는 한국어 모국어 화자의 녹음입니다." in instructions
    assert "통상적인 영어 철자로 표기하세요." in instructions
    assert "문법 오류·반복·미완성 표현은 그대로 보존하세요." in instructions
    assert "내용을 교정하거나 보충하지 마세요." in instructions

    question = "What is your favorite fast food?"
    repository.db.add(MessageModel(
        id=str(uuid4()), conversation_id=conversation_id, role=MessageRole.ASSISTANT, content=question,
    ))
    repository.db.commit()
    assert service.get_transcription_context(conversation_id, owner_id) == (
        "en", f"{instructions}\n\n대화 문맥:\n{question}",
    )
    with pytest.raises(NotFoundException):
        service.get_transcription_context(conversation_id, str(uuid4()))

    repository.db.add(MessageModel(
        id=str(uuid4()), conversation_id=conversation_id, role=MessageRole.USER, content="Burgers",
    ))
    repository.db.commit()
    assert service.get_transcription_context(conversation_id, owner_id) == ("en", instructions)


@pytest.mark.parametrize("native,target", [("en", "ko"), ("zh", "en"), ("zh", "ko")])
@pytest.mark.parametrize("context", [None, "What would you like?"])
def test_transcription_instructions_do_not_change_other_language_pairs(native, target, context):
    language = LearningLanguageContext(native_language=native, target_language=target)
    assert ConversationService.build_transcription_prompt(language, context) == context


def test_find_all_filters_conversations_by_profile_id():
    repository = _repository()
    owner_id = str(uuid4())
    other_id = str(uuid4())
    repository.db.add_all(
        [
            ProfileModel(id=owner_id, email="owner@example.com", name="Owner"),
            ProfileModel(id=other_id, email="other@example.com", name="Other"),
            ConversationModel(
                id=str(uuid4()),
                user_id=owner_id,
                title="Owner conversation",
                conversation_type=ConversationType.FREE_CHAT,
            ),
            ConversationModel(
                id=str(uuid4()),
                user_id=other_id,
                title="Other conversation",
                conversation_type=ConversationType.FREE_CHAT,
            ),
        ]
    )
    repository.db.commit()

    conversations = repository.find_all(owner_id)

    assert [conversation.title for conversation in conversations] == ["Owner conversation"]


def test_find_by_id_hides_conversation_from_other_profile():
    repository = _repository()
    owner_id = str(uuid4())
    other_id = str(uuid4())
    conversation_id = str(uuid4())
    repository.db.add_all(
        [
            ProfileModel(id=owner_id, email="owner@example.com", name="Owner"),
            ProfileModel(id=other_id, email="other@example.com", name="Other"),
            ConversationModel(
                id=conversation_id,
                user_id=owner_id,
                title="Owner conversation",
                conversation_type=ConversationType.FREE_CHAT,
            ),
        ]
    )
    repository.db.commit()

    try:
        repository.find_by_id(conversation_id, other_id)
    except NotFoundException:
        return

    raise AssertionError("conversation should be hidden from non-owner")


def test_message_page_filters_by_owner_without_separate_ownership_query():
    repository = _repository()
    owner_id, other_id = str(uuid4()), str(uuid4())
    owned_id, other_conversation_id = str(uuid4()), str(uuid4())
    repository.db.add_all([
        ProfileModel(id=owner_id, email="owner@example.com", name="Owner"),
        ProfileModel(id=other_id, email="other@example.com", name="Other"),
        ConversationModel(id=owned_id, user_id=owner_id, conversation_type=ConversationType.FREE_CHAT),
        ConversationModel(id=other_conversation_id, user_id=other_id, conversation_type=ConversationType.FREE_CHAT),
    ])
    repository.db.flush()
    repository.db.add_all([
        MessageModel(id=str(uuid4()), conversation_id=owned_id, role=MessageRole.USER, content="first"),
        MessageModel(id=str(uuid4()), conversation_id=owned_id, role=MessageRole.USER, content="second"),
        MessageModel(id=str(uuid4()), conversation_id=other_conversation_id, role=MessageRole.USER, content="private"),
    ])
    repository.db.commit()
    statements = []

    def capture(_connection, _cursor, statement, _parameters, _context, _many):
        statements.append(statement)

    engine = repository.db.get_bind()
    event.listen(engine, "before_cursor_execute", capture)
    try:
        page = ConversationService(repository).get_messages(owned_id, owner_id, limit=1)
    finally:
        event.remove(engine, "before_cursor_execute", capture)

    assert page.pagination.total_count == 2
    assert page.pagination.has_more is True
    assert len(page.results) == 1
    assert page.results[0].content in {"first", "second"}
    assert len(statements) == 2  # 소유자 조건이 있는 개수·페이지 조회
    assert all("user_id" in statement for statement in statements)

    with pytest.raises(NotFoundException):
        ConversationService(repository).get_messages(other_conversation_id, owner_id)
    with pytest.raises(NotFoundException):
        ConversationService(repository).get_messages(str(uuid4()), owner_id)


def test_empty_owned_conversation_returns_empty_page():
    repository = _repository()
    owner_id, conversation_id = str(uuid4()), str(uuid4())
    repository.db.add(ProfileModel(id=owner_id, email="owner@example.com", name="Owner"))
    repository.db.add(ConversationModel(
        id=conversation_id, user_id=owner_id, conversation_type=ConversationType.FREE_CHAT,
    ))
    repository.db.commit()

    page = ConversationService(repository).get_messages(conversation_id, owner_id)

    assert page.results == []
    assert page.pagination.total_count == 0


def test_conversation_model_has_default_language_snapshot():
    repository = _repository()
    owner_id = str(uuid4())
    repository.db.add(ProfileModel(id=owner_id, email="owner@example.com", name="Owner"))
    conversation = ConversationModel(
        id=str(uuid4()),
        user_id=owner_id,
        title="Language snapshot",
        conversation_type=ConversationType.FREE_CHAT,
    )

    saved = repository.save(conversation)

    assert saved.native_language == "ko"
    assert saved.target_language == "en"
    assert saved.feedback_language == "ko"
    assert saved.topic is None
    assert saved.topic_summary is None
    assert saved.conversation_direction is None
    assert saved.custom_focus is None


def test_roleplay_conversation_persists_long_role_without_manual_difficulty():
    repository = _repository()
    owner_id = str(uuid4())
    repository.db.add(ProfileModel(id=owner_id, email="owner@example.com", name="Owner"))
    long_role = "a friendly cafe barista taking an order " + "with practical follow-up questions " * 4
    conversation = ConversationModel(
        id=str(uuid4()),
        user_id=owner_id,
        title="Role: cafe practice",
        conversation_type=ConversationType.ROLE_PLAYING,
        role_character=long_role,
    )

    saved = repository.save(conversation)

    assert len(saved.role_character) > 100
    assert saved.role_character == long_role
    assert not hasattr(saved, "roleplay_difficulty")
