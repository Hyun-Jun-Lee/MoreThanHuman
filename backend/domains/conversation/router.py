"""
Conversation API Router
HTTP 요청/응답 처리

진단 v1 (2026-09-13): 시작·turn·message POST의 선택 X-Request-ID 헤더는
LatencyMiddleware에서 처리해요. JSON 계약은 유지하며 상세는 docs/DSL.md를 참조해요.
"""
import asyncio
import json
import logging
from typing import Literal
from uuid import UUID, uuid4

import httpx
from fastapi import APIRouter, Depends, Header, HTTPException, Query, Request, status
from fastapi.responses import StreamingResponse
from pydantic import ValidationError
from sqlalchemy.orm import Session

from config import get_settings
from database import SessionLocal, get_db
from domains.auth.dependencies import (
    AuthenticatedUser,
    get_current_ai_profile,
    get_current_profile,
    get_current_user,
    get_current_user_from_token_param,
)
from domains.auth.models import ProfileModel
from domains.conversation.enums import ConversationType
from domains.conversation.models import ConversationModel, MessageModel, StreamTurnModel
from domains.conversation.repository import ConversationRepository
from domains.conversation.repository import ConversationLocked, ConversationSlotsFull, ConversationTurnsFull, GuestTurnsFull, PreviousTurnUnresolved, SuggestedStartInProgress
from domains.conversation.schemas import (
    Conversation,
    ConversationAccess,
    ConversationResponse,
    ConversationTurnAccess,
    MessageResponse,
    MultimodalConversationResponse,
    MultimodalMessageResponse,
    PaginatedConversations,
    PaginatedMessages,
    SendMessageRequest,
    StartFreeChatRequest,
    StartRoleplayRequest,
    StartSuggestedFreeChatRequest,
    SuggestedFreeChatResponse,
    UpdateTitleRequest,
    ReadRepliesRequest,
    UnreadReplies,
)
from domains.conversation.service import ConversationService
from domains.conversation.audio_cache_flow import cache_files, new_writer, persist_writer
from domains.conversation.audio_cache_store import AudioCacheStore
from domains.conversation.stream_audio import completed_sentences, event_line
from domains.conversation.stream_flow import PreparedGeneration, complete_generated_text, prepare_generation
from domains.conversation.stream_pipeline import stream_answer
from domains.conversation.stream_turns import StreamTurnConflict, StreamTurnStore, turn_status
from domains.voice.schemas import VoiceAudioError, VoiceAudioResponse, VoiceInputMode
from domains.voice.service import VoiceService
from shared.language import ensure_language_context, language_context_to_dict
from shared.latency import current_trace_id, latency_span
from shared.exceptions import (
    AppException,
    ExternalAPIException,
    NotFoundException,
    RateLimitException,
    ValidationException,
)
from shared.credit_ledger import CreditsExhausted
from shared.types import ErrorResponse, SuccessResponse
from shared.background_tasks import BackgroundTaskRegistry, get_background_tasks
from shared.http_clients import get_ai_http_client
from shared.logging_config import log_event, log_exception

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/api/conversations", tags=["conversations"])
settings = get_settings()


def _access_conflict(code: str, message: str) -> HTTPException:
    action = {'CONVERSATION_SLOTS_FULL': 'buy_slots', 'CONVERSATION_TURNS_FULL': 'buy_turns'}.get(code)
    return HTTPException(
        status_code=status.HTTP_409_CONFLICT,
        detail={"code": code, "message": message, **({'limit_action': action} if action else {})},
    )


def _guest_turns_conflict(message: str) -> HTTPException:
    return HTTPException(
        status_code=status.HTTP_409_CONFLICT,
        detail={
            "code": "GUEST_TURNS_FULL",
            "message": message,
            "turn_scope": "account",
            "remaining_turns": 0,
            "limit_action": "login",
        },
    )


FREE_CHAT_REQUEST_BODY_OPENAPI = {
    "content": {
        "application/json": {
            "schema": {
                "type": "object",
                "required": ["first_message"],
                "properties": {
                    "first_message": {"type": "string"},
                    "tts_accent": {"type": "string", "enum": ["us", "gb", "au"]},
                    "search_context": {"type": "string", "nullable": True},
                    "topic": {"type": "string", "nullable": True},
                    "conversation_direction": {"type": "string", "nullable": True},
                    "selected_question": {"type": "string", "nullable": True},
                    "include_audio_response": {"type": "boolean", "default": False},
                },
            }
        },
        "multipart/form-data": {
            "schema": {
                "type": "object",
                "properties": {
                    "first_message": {"type": "string"},
                    "tts_accent": {"type": "string", "enum": ["us", "gb", "au"]},
                    "text": {"type": "string"},
                    "audio_file": {"type": "string", "format": "binary"},
                    "search_context": {"type": "string"},
                    "topic": {"type": "string"},
                    "conversation_direction": {"type": "string"},
                    "selected_question": {"type": "string"},
                    "include_audio_response": {"type": "boolean", "default": False},
                },
            }
        },
        "application/x-www-form-urlencoded": {
            "schema": {
                "type": "object",
                "properties": {
                    "first_message": {"type": "string"},
                    "tts_accent": {"type": "string", "enum": ["us", "gb", "au"]},
                    "text": {"type": "string"},
                    "search_context": {"type": "string"},
                    "topic": {"type": "string"},
                    "conversation_direction": {"type": "string"},
                    "selected_question": {"type": "string"},
                    "include_audio_response": {"type": "boolean", "default": False},
                },
            }
        },
    }
}

TURN_REQUEST_BODY_OPENAPI = {
    "content": {
        "application/json": {
            "schema": {
                "type": "object",
                "properties": {
                    "text": {"type": "string"},
                    "message": {"type": "string"},
                    "include_audio_response": {"type": "boolean", "default": False},
                },
            }
        },
        "multipart/form-data": {
            "schema": {
                "type": "object",
                "properties": {
                    "text": {"type": "string"},
                    "message": {"type": "string"},
                    "audio_file": {"type": "string", "format": "binary"},
                    "include_audio_response": {"type": "boolean", "default": False},
                },
            }
        },
        "application/x-www-form-urlencoded": {
            "schema": {
                "type": "object",
                "properties": {
                    "text": {"type": "string"},
                    "message": {"type": "string"},
                    "include_audio_response": {"type": "boolean", "default": False},
                },
            }
        },
    }
}


# Dependency
def get_conversation_service(
    db: Session = Depends(get_db),
    http_client: httpx.AsyncClient = Depends(get_ai_http_client),
    background_tasks: BackgroundTaskRegistry = Depends(get_background_tasks),
) -> ConversationService:
    """Conversation Service 의존성"""
    repository = ConversationRepository(db)
    return ConversationService(repository, http_client=http_client, background_tasks=background_tasks)


ACCENT_VOICES = {
    "us": "en-US-Harper:MAI-Voice-2.1-Flash",
    "au": "en-AU-Isla:MAI-Voice-2.1-Flash",
    "gb": "en-GB-Emily:MAI-Voice-2.1-Flash",
}


def get_voice_service(
    http_client: httpx.AsyncClient = Depends(get_ai_http_client),
    tts_accent: Literal["us", "au", "gb"] | None = Query(default=None),
    tts_speed: float | None = Query(default=None, ge=0.5, le=2.0, allow_inf_nan=False),
) -> VoiceService:
    """Voice Service 의존성"""
    if tts_accent and settings.tts_model != "microsoft/mai-voice-2.1-flash":
        raise HTTPException(status_code=422, detail="tts_accent requires MAI-Voice-2.1-Flash")
    service = VoiceService(
        http_client=http_client,
        voice=ACCENT_VOICES[tts_accent] if tts_accent else None,
        speed=tts_speed,
    )
    service.request_accent = tts_accent
    return service


def _use_accent(voice_service: VoiceService, accent: str) -> None:
    """저장 설정은 쿼리를 생략한 요청에 적용해요."""
    if isinstance(voice_service, VoiceService) and not getattr(voice_service, "request_accent", None):
        if settings.tts_model == "microsoft/mai-voice-2.1-flash":
            voice_service.select_voice(ACCENT_VOICES[accent])


def _start_accent(body, voice_service: VoiceService) -> str:
    requested = getattr(voice_service, "request_accent", None)
    selected = body.tts_accent
    if requested and selected and requested != selected:
        raise HTTPException(status_code=422, detail="Conflicting tts_accent values")
    accent = selected or requested or "us"
    if selected and settings.tts_model != "microsoft/mai-voice-2.1-flash":
        raise HTTPException(status_code=422, detail="tts_accent requires MAI-Voice-2.1-Flash")
    _use_accent(voice_service, accent)
    return accent


def _prepared_stream_response(
    prepared: PreparedGeneration, *, user_id: str, service: ConversationService,
    voice_service: VoiceService,
) -> StreamingResponse:
    _use_accent(voice_service, prepared.tts_accent)
    trace_id = current_trace_id()
    deltas = service.stream_response(prepared.system_prompt, prepared.history, prepared.prompt)
    if prepared.fixed_answer is not None:
        async def fixed_deltas():
            yield prepared.fixed_answer
        deltas = fixed_deltas()
    service.repository.db.close()

    def mark_audio(error_code: str | None) -> None:
        with SessionLocal() as db:
            StreamTurnStore(db).complete_audio(
                prepared.turn_id, error_code=error_code, attempt_id=prepared.attempt_id,
            )

    def mark_failed(error_code: str) -> None:
        with SessionLocal() as db:
            StreamTurnStore(db).fail(prepared.turn_id, error_code, attempt_id=prepared.attempt_id)

    return StreamingResponse(
        stream_answer(
            turn_id=prepared.turn_id, attempt_id=prepared.attempt_id,
            trace_id=trace_id, deltas=deltas, voice_service=voice_service,
            conversation_id=prepared.conversation_id,
            user_message_id=prepared.user_message_id,
            input_mode=prepared.input_mode, user_text=prepared.user_text,
            save_answer=lambda answer: complete_generated_text(user_id, prepared, answer),
            mark_audio=mark_audio, mark_failed=mark_failed,
        ),
        media_type="application/x-ndjson; charset=utf-8",
        headers={"Cache-Control": "no-store", "X-Accel-Buffering": "no"},
    )


def _prepare_stream_or_http_error(**kwargs) -> PreparedGeneration:
    try:
        with latency_span("stream_prepare", operation=kwargs.get("kind") or "retry"):
            return prepare_generation(**kwargs)
    except LookupError as error:
        raise HTTPException(status_code=404, detail="turn을 찾을 수 없어요") from error
    except StreamTurnConflict as error:
        raise _access_conflict(error.code, "요청 상태를 확인한 뒤 다시 시도해 주세요") from error
    except GuestTurnsFull as error:
        raise _guest_turns_conflict(error.message) from error
    except ConversationSlotsFull as error:
        raise _access_conflict("CONVERSATION_SLOTS_FULL", error.message) from error
    except ConversationTurnsFull as error:
        raise _access_conflict("CONVERSATION_TURNS_FULL", error.message) from error
    except ConversationLocked as error:
        raise _access_conflict("CONVERSATION_LOCKED", error.message) from error
    except PreviousTurnUnresolved as error:
        raise _access_conflict("PREVIOUS_TURN_UNRESOLVED", error.message) from error
    except NotFoundException as error:
        raise HTTPException(status_code=404, detail=error.message) from error
    except CreditsExhausted as error:
        raise _access_conflict("CONVERSATION_TURNS_FULL", error.message)
    except AppException as error:
        raise HTTPException(status_code=400, detail=error.message) from error


def _saved_question_audio_response(
    *, turn_id: str, attempt_id: str, trace_id: str | None,
    conversation_id: str, assistant_message_id: str, text: str,
    voice_service: VoiceService,
) -> StreamingResponse:
    async def events():
        seq = 0
        audio_done = False
        audio_status = "completed"
        cache_writer = new_writer(getattr(voice_service, "audio_profile", None))
        try:
            yield event_line("turn_started", seq, turn_id, attempt_id,
                             trace_id=trace_id, conversation_id=conversation_id)
            seq += 1
            yield event_line("text_delta", seq, turn_id, attempt_id, delta=text)
            seq += 1
            sentences = completed_sentences(text)
            if not sentences:
                raise ValueError("Saved first question is empty")
            for segment_index, sentence in enumerate(sentences):
                audio = await voice_service.synthesize_response(sentence)
                yield event_line("audio_segment", seq, turn_id, attempt_id,
                                 segment_index=segment_index, text=sentence,
                                 content_type=audio.content_type, format=audio.format,
                                 base64=audio.base64)
                seq += 1
                if cache_writer is not None:
                    try:
                        await cache_writer.add(segment_index, sentence, audio)
                    except Exception:
                        logger.exception("Suggested question audio cache write failed", extra={"turn_id": turn_id})
                        await cache_writer.abort()
                        cache_writer = None
            if cache_writer is not None:
                await persist_writer(cache_writer, assistant_message_id, text)
                cache_writer = None
            with SessionLocal() as db:
                StreamTurnStore(db).complete_audio(turn_id, attempt_id=attempt_id)
            audio_done = True
        except Exception:
            logger.exception("Suggested first-question audio streaming failed", extra={"turn_id": turn_id})
            audio_status = "failed"
            with SessionLocal() as db:
                StreamTurnStore(db).complete_audio(turn_id, error_code="AUDIO_FAILED", attempt_id=attempt_id)
            audio_done = True
            yield event_line("audio_error", seq, turn_id, attempt_id, code="AUDIO_FAILED")
            seq += 1
        finally:
            if cache_writer is not None:
                await cache_writer.abort()
            if not audio_done:
                with SessionLocal() as db:
                    StreamTurnStore(db).complete_audio(turn_id, error_code="STREAM_DISCONNECTED", attempt_id=attempt_id)
        if audio_done:
            yield event_line("turn_completed", seq, turn_id, attempt_id,
                             conversation_id=conversation_id,
                             assistant_message_id=assistant_message_id,
                             text=text, audio_status=audio_status)

    return StreamingResponse(events(), media_type="application/x-ndjson; charset=utf-8",
                             headers={"Cache-Control": "no-store", "X-Accel-Buffering": "no"})


def _parse_bool_form_value(value: object, *, default: bool = False) -> bool:
    """form/json bool 값을 안전하게 변환"""
    if value is None:
        return default
    if isinstance(value, bool):
        return value
    return str(value).strip().lower() in {"1", "true", "yes", "y", "on"}


def _validation_error_response(exc: ValidationError) -> HTTPException:
    """Pydantic validation error를 FastAPI 422 형태로 변환"""
    return HTTPException(
        status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        detail=exc.errors(),
    )


def _is_form_content_type(content_type: str) -> bool:
    """form 요청 여부 확인"""
    return content_type.startswith("multipart/form-data") or content_type.startswith(
        "application/x-www-form-urlencoded"
    )


def _is_json_content_type(content_type: str) -> bool:
    """JSON 요청 여부 확인"""
    return content_type.startswith("application/json")


def _enforce_voice_content_length_limit(http_request: Request) -> None:
    """multipart/form 요청의 body 크기를 form 파싱 전에 1차 제한"""
    content_length = http_request.headers.get("content-length")
    if not content_length:
        return

    try:
        length = int(content_length)
    except ValueError:
        return

    max_bytes = settings.voice_max_upload_mb * 1024 * 1024
    form_overhead_allowance = 1024 * 1024
    if length > max_bytes + form_overhead_allowance:
        raise ValidationException(
            f"request body exceeds {settings.voice_max_upload_mb} MB upload limit.",
            details={"max_upload_mb": settings.voice_max_upload_mb},
        )


def _reject_unsupported_content_type(content_type: str) -> None:
    """지원하지 않는 요청 Content-Type 거절"""
    if _is_json_content_type(content_type) or _is_form_content_type(content_type):
        return
    raise HTTPException(
        status_code=status.HTTP_415_UNSUPPORTED_MEDIA_TYPE,
        detail=(
            "Unsupported Content-Type. Use application/json, multipart/form-data, "
            "or application/x-www-form-urlencoded."
        ),
    )


async def _parse_free_chat_input(http_request: Request) -> tuple[StartFreeChatRequest, bool, object | None]:
    """JSON 또는 multipart free-chat 시작 요청 파싱"""
    content_type = http_request.headers.get("content-type", "")
    _reject_unsupported_content_type(content_type)

    if _is_form_content_type(content_type):
        _enforce_voice_content_length_limit(http_request)
        form = await http_request.form()
        audio_file = form.get("audio_file")
        include_audio_response = _parse_bool_form_value(form.get("include_audio_response"))
        payload = {
            "first_message": form.get("first_message") or form.get("text") or "",
            "search_context": form.get("search_context"),
            "topic": form.get("topic"),
            "conversation_direction": form.get("conversation_direction"),
            "selected_question": form.get("selected_question"),
            "custom_focus": form.get("custom_focus"),
            "tts_accent": form.get("tts_accent"),
        }
        return StartFreeChatRequest.model_validate(payload), include_audio_response, audio_file

    try:
        payload = await http_request.json()
    except json.JSONDecodeError:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Malformed JSON body.")
    include_audio_response = _parse_bool_form_value(payload.get("include_audio_response"))
    return StartFreeChatRequest.model_validate(payload), include_audio_response, None


async def _parse_turn_input(http_request: Request) -> tuple[str | None, bool, object | None]:
    """JSON 또는 multipart turn 요청 파싱"""
    content_type = http_request.headers.get("content-type", "")
    _reject_unsupported_content_type(content_type)

    if _is_form_content_type(content_type):
        _enforce_voice_content_length_limit(http_request)
        form = await http_request.form()
        return (
            form.get("text") or form.get("message"),
            _parse_bool_form_value(form.get("include_audio_response")),
            form.get("audio_file"),
        )

    try:
        payload = await http_request.json()
    except json.JSONDecodeError:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Malformed JSON body.")
    return (
        payload.get("text") or payload.get("message"),
        _parse_bool_form_value(payload.get("include_audio_response")),
        None,
    )


async def _synthesize_optional_audio(
    *,
    include_audio_response: bool,
    response_text: str,
    voice_service: VoiceService,
) -> tuple[VoiceAudioResponse | None, VoiceAudioError | None]:
    """요청 시 AI 응답 TTS를 생성하고 실패는 응답 필드로 격리"""
    if not include_audio_response:
        return None, None

    try:
        audio = await voice_service.synthesize_response(response_text)
        return audio, None
    except CreditsExhausted as exc:
        raise _access_conflict("CONVERSATION_TURNS_FULL", exc.message)
    except AppException as exc:
        return None, VoiceAudioError(
            message=exc.message,
            provider=voice_service.provider.get_provider_name(),
        )


# Endpoints
@router.post(
    "/start/free-chat/",
    response_model=SuccessResponse[MultimodalConversationResponse],
    openapi_extra={"requestBody": FREE_CHAT_REQUEST_BODY_OPENAPI},
)
async def start_free_chat_conversation(
    http_request: Request,
    current_user: ProfileModel = Depends(get_current_ai_profile),
    service: ConversationService = Depends(get_conversation_service),
    voice_service: VoiceService = Depends(get_voice_service),
):
    """자유 대화 시작"""
    try:
        if settings.conversation_access_enabled or getattr(current_user, "is_guest", False):
            service.assert_can_create(current_user.id)
        request, include_audio_response, audio_file = await _parse_free_chat_input(http_request)
        accent = _start_accent(request, voice_service)
        input_mode, first_message = await voice_service.resolve_input_text(
            text=request.first_message,
            audio_file=audio_file,
            language=ensure_language_context(current_user.language).target_language.value,
            prompt=ConversationService.build_transcription_prompt(
                ensure_language_context(current_user.language), request.selected_question,
            ),
        )
        response = await service.start_free_chat_conversation(
            first_message,
            request.search_context,
            user_id=current_user.id,
            topic=request.topic,
            conversation_direction=(
                request.conversation_direction.value
                if request.conversation_direction
                else None
            ),
            **({"tts_accent": accent} if accent != "us" else {}),
            selected_question=request.selected_question,
            custom_focus=request.custom_focus,
            language_context=ensure_language_context(getattr(current_user, "language", None)),
            nickname=getattr(current_user, "nickname", None),
        )
        audio, audio_error = await _synthesize_optional_audio(
            include_audio_response=include_audio_response,
            response_text=response.response,
            voice_service=voice_service,
        )
        data = MultimodalConversationResponse(
            **response.model_dump(),
            input_mode=input_mode,
            transcript=first_message,
            audio=audio,
            audio_error=audio_error,
        )
        return SuccessResponse(data=data, message="자유 대화가 시작되었습니다")
    except ValidationError as e:
        raise _validation_error_response(e)
    except GuestTurnsFull as e:
        raise _guest_turns_conflict(e.message)
    except ConversationSlotsFull as e:
        raise _access_conflict("CONVERSATION_SLOTS_FULL", e.message)
    except RateLimitException as e:
        log_exception(e, status_code=429, error_code="RATE_LIMITED")
        raise HTTPException(status_code=status.HTTP_429_TOO_MANY_REQUESTS, detail=e.message)
    except ExternalAPIException as e:
        log_exception(e, status_code=502, error_code="EXTERNAL_API_FAILED")
        raise HTTPException(status_code=status.HTTP_502_BAD_GATEWAY, detail=e.message)
    except CreditsExhausted as e:
        raise _access_conflict("CONVERSATION_TURNS_FULL", e.message)
    except AppException as e:
        log_exception(e, status_code=400, error_code=type(e).__name__)
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=e.message)
    except HTTPException:
        raise
    except Exception as e:
        log_exception(e, status_code=500, error_code="UNHANDLED_EXCEPTION")
        raise HTTPException(status_code=status.HTTP_500_INTERNAL_SERVER_ERROR, detail=str(e))


@router.post(
    "/start/free-chat/suggested/",
    response_model=SuccessResponse[SuggestedFreeChatResponse],
)
async def start_suggested_free_chat(
    request: StartSuggestedFreeChatRequest,
    current_user: ProfileModel = Depends(get_current_ai_profile),
    service: ConversationService = Depends(get_conversation_service),
    voice_service: VoiceService = Depends(get_voice_service),
):
    try:
        response = await service.start_suggested_free_chat(
            str(request.topic_id), str(request.start_request_id), current_user.id,
            ensure_language_context(current_user.language),
            **({"tts_accent": _start_accent(request, voice_service)} if request.tts_accent or getattr(voice_service, "request_accent", None) else {}),
        )
        _use_accent(voice_service, getattr(response, "tts_accent", "us"))
        audio, audio_error = await _synthesize_optional_audio(
            include_audio_response=request.include_audio_response,
            response_text=response.response,
            voice_service=voice_service,
        )
        return SuccessResponse(data=response.model_copy(update={"audio": audio, "audio_error": audio_error}))
    except GuestTurnsFull as error:
        raise _guest_turns_conflict(error.message)
    except ConversationSlotsFull as error:
        raise _access_conflict("CONVERSATION_SLOTS_FULL", error.message)
    except SuggestedStartInProgress as error:
        raise _access_conflict("START_IN_PROGRESS", error.message)
    except NotFoundException as error:
        raise HTTPException(status_code=404, detail=error.message)
    except RateLimitException as error:
        raise HTTPException(status_code=429, detail=error.message)
    except ExternalAPIException as error:
        raise HTTPException(status_code=502, detail=error.message)
    except CreditsExhausted as error:
        raise _access_conflict("CONVERSATION_TURNS_FULL", error.message)
    except AppException as error:
        raise HTTPException(status_code=400, detail=error.message)


@router.post(
    "/start/free-chat/suggested/stream/",
    response_class=StreamingResponse,
    responses={
        200: {"content": {"application/x-ndjson": {"schema": {"type": "string"}}}}
    },
)
async def start_suggested_free_chat_stream(
    body: StartSuggestedFreeChatRequest,
    idempotency_key: UUID = Header(alias="Idempotency-Key"),
    current_user: ProfileModel = Depends(get_current_ai_profile),
    service: ConversationService = Depends(get_conversation_service),
    voice_service: VoiceService = Depends(get_voice_service),
):
    """저장된 첫 질문을 문장별 완성 오디오와 함께 전송해요."""
    if idempotency_key != body.start_request_id:
        raise HTTPException(status_code=400, detail="Idempotency-Key와 start_request_id가 달라요")
    trace_id = current_trace_id()
    user_id = current_user.id
    with SessionLocal() as db:
        store = StreamTurnStore(db)
        try:
            turn = store.reserve(
                user_id=user_id, request_id=str(idempotency_key), kind="suggested_start",
                input_data={"topic_id": str(body.topic_id), "start_request_id": str(body.start_request_id),
                            "tts_accent": _start_accent(body, voice_service)},
            )
        except StreamTurnConflict as error:
            raise _access_conflict(error.code, "요청 상태를 조회한 뒤 다시 시도해 주세요")
        turn_id, attempt_id = turn.id, turn.attempt_id
    try:
        response = await service.start_suggested_free_chat(
            str(body.topic_id), str(body.start_request_id), user_id,
            ensure_language_context(current_user.language),
            **({"tts_accent": _start_accent(body, voice_service)} if body.tts_accent or getattr(voice_service, "request_accent", None) else {}),
        )
        with SessionLocal() as db:
            StreamTurnStore(db).complete_text(
                turn_id, conversation_id=str(response.conversation_id),
                assistant_message_id=str(response.assistant_message_id),
                attempt_id=attempt_id,
            )
    except Exception as error:
        with SessionLocal() as db:
            StreamTurnStore(db).fail(turn_id, "START_FAILED")
        if isinstance(error, GuestTurnsFull):
            raise _guest_turns_conflict(error.message)
        if isinstance(error, ConversationSlotsFull):
            raise _access_conflict("CONVERSATION_SLOTS_FULL", error.message)
        if isinstance(error, SuggestedStartInProgress):
            raise _access_conflict("START_IN_PROGRESS", error.message)
        if isinstance(error, NotFoundException):
            raise HTTPException(status_code=404, detail=error.message)
        if isinstance(error, CreditsExhausted):
            raise _access_conflict("CONVERSATION_TURNS_FULL", error.message)
        if isinstance(error, AppException):
            raise HTTPException(status_code=400, detail=error.message)
        raise

    _use_accent(voice_service, getattr(response, "tts_accent", "us"))
    service.repository.db.close()
    return _saved_question_audio_response(
        turn_id=turn_id, attempt_id=attempt_id, trace_id=trace_id,
        conversation_id=str(response.conversation_id),
        assistant_message_id=str(response.assistant_message_id),
        text=response.response, voice_service=voice_service,
    )


@router.get("/turns/{turn_id}/", response_model=SuccessResponse[dict])
async def get_stream_turn(
    turn_id: UUID,
    current_user: AuthenticatedUser = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    with latency_span("handler", operation="turn_status"):
        turn = StreamTurnStore(db).get(current_user.id, str(turn_id))
        if turn is None:
            raise HTTPException(status_code=404, detail="turn을 찾을 수 없어요")
        return SuccessResponse(data=turn_status(turn))


@router.get("/turns/by-request/{request_id}/", response_model=SuccessResponse[dict])
async def get_stream_turn_by_request(
    request_id: UUID,
    current_user: AuthenticatedUser = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    with latency_span("handler", operation="turn_by_request"):
        turn = db.query(StreamTurnModel).filter_by(
            user_id=current_user.id, request_id=str(request_id),
        ).one_or_none()
        if turn is None:
            raise HTTPException(status_code=404, detail="turn을 찾을 수 없어요")
        return SuccessResponse(data=turn_status(StreamTurnStore(db).get(current_user.id, turn.id)))


@router.get("/{conversation_id}/turns/", response_model=SuccessResponse[list[dict]])
async def list_stream_turns(
    conversation_id: UUID,
    current_user: AuthenticatedUser = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    with latency_span("handler", operation="turn_list"):
        conversation = db.query(ConversationModel).filter_by(id=str(conversation_id), user_id=current_user.id).one_or_none()
        if conversation is None:
            raise HTTPException(status_code=404, detail="대화를 찾을 수 없어요")
        turns = StreamTurnStore(db).unresolved(current_user.id, str(conversation_id))
        log_event(
            "conversation.stream.unresolved",
            pending_count=sum(turn.status == "pending" for turn in turns),
            failed_count=sum(turn.status == "failed" for turn in turns),
        )
        return SuccessResponse(data=[turn_status(turn) for turn in turns])


_STREAM_RESPONSES = {200: {"content": {"application/x-ndjson": {"schema": {"type": "string"}}}}}


@router.post("/start/free-chat/stream/", response_class=StreamingResponse,
             responses=_STREAM_RESPONSES, openapi_extra={"requestBody": FREE_CHAT_REQUEST_BODY_OPENAPI})
async def start_free_chat_stream(
    http_request: Request,
    idempotency_key: UUID = Header(alias="Idempotency-Key"),
    current_user: ProfileModel = Depends(get_current_ai_profile),
    service: ConversationService = Depends(get_conversation_service),
    voice_service: VoiceService = Depends(get_voice_service),
):
    try:
        with latency_span("stream_input", operation="free_chat_start"):
            body, _, audio_file = await _parse_free_chat_input(http_request)
            accent = _start_accent(body, voice_service)
            input_mode, first_message = await voice_service.resolve_input_text(
                text=body.first_message, audio_file=audio_file,
                language=ensure_language_context(current_user.language).target_language.value,
                prompt=ConversationService.build_transcription_prompt(
                    ensure_language_context(current_user.language), body.selected_question,
                ),
            )
    except ValidationError as error:
        raise _validation_error_response(error) from error
    except CreditsExhausted as error:
        raise _access_conflict("CONVERSATION_TURNS_FULL", error.message)
    except AppException as error:
        raise HTTPException(status_code=400, detail=error.message) from error
    prepared = _prepare_stream_or_http_error(
        user_id=current_user.id, request_id=str(idempotency_key), kind="free_chat_start",
        input_data={
            "text": first_message, "input_mode": input_mode.value, "tts_accent": accent,
            "search_context": body.search_context, "topic": body.topic,
            "conversation_direction": body.conversation_direction.value if body.conversation_direction else None,
            "selected_question": body.selected_question, "custom_focus": body.custom_focus,
            "language": language_context_to_dict(ensure_language_context(current_user.language)),
        },
        http_client=service.http_client, background_tasks=service.background_tasks,
        nickname=getattr(current_user, "nickname", None),
    )
    return _prepared_stream_response(prepared, user_id=current_user.id,
                                     service=service, voice_service=voice_service)


@router.post("/start/roleplay/stream/", response_class=StreamingResponse, responses=_STREAM_RESPONSES)
async def start_roleplay_stream(
    body: StartRoleplayRequest,
    idempotency_key: UUID = Header(alias="Idempotency-Key"),
    current_user: ProfileModel = Depends(get_current_ai_profile),
    service: ConversationService = Depends(get_conversation_service),
    voice_service: VoiceService = Depends(get_voice_service),
):
    prepared = _prepare_stream_or_http_error(
        user_id=current_user.id, request_id=str(idempotency_key), kind="roleplay_start",
        input_data={
            "role_character": body.role_character, "search_context": body.search_context,
            "tts_accent": _start_accent(body, voice_service),
            "language": language_context_to_dict(ensure_language_context(current_user.language)),
        },
        http_client=service.http_client, background_tasks=service.background_tasks,
        nickname=getattr(current_user, "nickname", None),
    )
    return _prepared_stream_response(prepared, user_id=current_user.id,
                                     service=service, voice_service=voice_service)


@router.post("/{conversation_id}/turn/stream/", response_class=StreamingResponse,
             responses=_STREAM_RESPONSES, openapi_extra={"requestBody": TURN_REQUEST_BODY_OPENAPI})
async def send_turn_stream(
    conversation_id: UUID,
    http_request: Request,
    idempotency_key: UUID = Header(alias="Idempotency-Key"),
    current_user: ProfileModel = Depends(get_current_ai_profile),
    service: ConversationService = Depends(get_conversation_service),
    voice_service: VoiceService = Depends(get_voice_service),
):
    try:
        with latency_span("stream_input", operation="turn"):
            text, _, audio_file = await _parse_turn_input(http_request)
            language, prompt = (
                service.get_transcription_context(str(conversation_id), current_user.id)
                if audio_file else (None, None)
            )
            input_mode, user_text = await voice_service.resolve_input_text(
                text=text, audio_file=audio_file, language=language, prompt=prompt,
            )
    except CreditsExhausted as error:
        raise _access_conflict("CONVERSATION_TURNS_FULL", error.message)
    except NotFoundException as error:
        raise HTTPException(status_code=404, detail=error.message) from error
    except AppException as error:
        raise HTTPException(status_code=400, detail=error.message) from error
    prepared = _prepare_stream_or_http_error(
        user_id=current_user.id, request_id=str(idempotency_key), kind="turn",
        input_data={"conversation_id": str(conversation_id), "text": user_text,
                    "input_mode": input_mode.value},
        http_client=service.http_client, background_tasks=service.background_tasks,
        nickname=getattr(current_user, "nickname", None),
    )
    return _prepared_stream_response(prepared, user_id=current_user.id,
                                     service=service, voice_service=voice_service)


@router.post("/{conversation_id}/message/stream/", response_class=StreamingResponse,
             responses=_STREAM_RESPONSES)
async def send_message_stream(
    conversation_id: UUID,
    body: SendMessageRequest,
    idempotency_key: UUID = Header(alias="Idempotency-Key"),
    current_user: ProfileModel = Depends(get_current_ai_profile),
    service: ConversationService = Depends(get_conversation_service),
    voice_service: VoiceService = Depends(get_voice_service),
):
    user_text = VoiceService.normalize_text(body.message)
    if user_text is None:
        raise HTTPException(status_code=422, detail="message가 비어 있어요")
    prepared = _prepare_stream_or_http_error(
        user_id=current_user.id, request_id=str(idempotency_key), kind="message",
        input_data={"conversation_id": str(conversation_id), "text": user_text,
                    "input_mode": "text"},
        http_client=service.http_client, background_tasks=service.background_tasks,
        nickname=getattr(current_user, "nickname", None),
    )
    return _prepared_stream_response(prepared, user_id=current_user.id,
                                     service=service, voice_service=voice_service)


@router.post("/turns/{turn_id}/retry/stream/", response_class=StreamingResponse,
             responses=_STREAM_RESPONSES)
async def retry_stream_turn(
    turn_id: UUID,
    idempotency_key: UUID = Header(alias="Idempotency-Key"),
    current_user: ProfileModel = Depends(get_current_ai_profile),
    service: ConversationService = Depends(get_conversation_service),
    voice_service: VoiceService = Depends(get_voice_service),
):
    with SessionLocal() as db:
        turn = StreamTurnStore(db).get(current_user.id, str(turn_id))
        if turn is None:
            raise HTTPException(status_code=404, detail="turn을 찾을 수 없어요")
        if turn.conversation_id:
            ConversationRepository(db).find_by_id(turn.conversation_id, current_user.id)
            access_enabled = ConversationRepository(db).access_enabled_for(
                current_user.id, configured=settings.conversation_access_enabled
            )
            if access_enabled and turn.kind in {"turn", "message", "free_chat_start"}:
                # 이미 확정된 사용자 발화는 다시 세지 않지만 현재 잠금은 확인해요.
                conversation = db.query(ConversationModel).filter_by(id=turn.conversation_id).one()
                if not conversation.slot_active:
                    raise _access_conflict("CONVERSATION_LOCKED", "읽기 전용 대화예요")
        kind = turn.kind
        saved_input = json.loads(turn.input_json)
    if kind == "suggested_start":
        with SessionLocal() as db:
            try:
                retried = StreamTurnStore(db).retry(
                    user_id=current_user.id, turn_id=str(turn_id),
                    request_id=str(idempotency_key),
                )
            except StreamTurnConflict as error:
                raise _access_conflict(error.code, "요청 상태를 확인한 뒤 다시 시도해 주세요") from error
            attempt_id = retried.attempt_id
        try:
            response = await service.start_suggested_free_chat(
                saved_input["topic_id"], saved_input["start_request_id"],
                current_user.id, ensure_language_context(current_user.language),
                **({"tts_accent": saved_input["tts_accent"]} if saved_input.get("tts_accent", "us") != "us" else {}),
            )
            with SessionLocal() as db:
                StreamTurnStore(db).complete_text(
                    str(turn_id), conversation_id=str(response.conversation_id),
                    assistant_message_id=str(response.assistant_message_id),
                    attempt_id=attempt_id,
                )
        except Exception as error:
            with SessionLocal() as db:
                StreamTurnStore(db).fail(str(turn_id), "START_FAILED", attempt_id=attempt_id)
            if isinstance(error, GuestTurnsFull):
                raise _guest_turns_conflict(error.message) from error
            if isinstance(error, ConversationSlotsFull):
                raise _access_conflict("CONVERSATION_SLOTS_FULL", error.message) from error
            if isinstance(error, NotFoundException):
                raise HTTPException(status_code=404, detail=error.message) from error
            if isinstance(error, CreditsExhausted):
                raise _access_conflict("CONVERSATION_TURNS_FULL", error.message) from error
            if isinstance(error, AppException):
                raise HTTPException(status_code=400, detail=error.message) from error
            raise
        _use_accent(voice_service, getattr(response, "tts_accent", "us"))
        service.repository.db.close()
        return _saved_question_audio_response(
            turn_id=str(turn_id), attempt_id=attempt_id,
            trace_id=current_trace_id(), conversation_id=str(response.conversation_id),
            assistant_message_id=str(response.assistant_message_id),
            text=response.response, voice_service=voice_service,
        )
    prepared = _prepare_stream_or_http_error(
        user_id=current_user.id, request_id=str(idempotency_key), kind=None,
        input_data=None, retry_turn_id=str(turn_id),
        http_client=service.http_client, background_tasks=service.background_tasks,
        nickname=getattr(current_user, "nickname", None),
    )
    return _prepared_stream_response(prepared, user_id=current_user.id,
                                     service=service, voice_service=voice_service)


@router.post("/messages/{assistant_message_id}/audio/stream/", response_class=StreamingResponse,
             responses=_STREAM_RESPONSES)
async def retry_stream_audio(
    assistant_message_id: UUID,
    current_user: ProfileModel = Depends(get_current_ai_profile),
    voice_service: VoiceService = Depends(get_voice_service),
):
    message_id = str(assistant_message_id)
    with SessionLocal() as db:
        turn = db.query(StreamTurnModel).filter_by(
            user_id=current_user.id, assistant_message_id=message_id,
        ).one_or_none()
        if turn is None:
            raise HTTPException(status_code=404, detail="음성 turn을 찾을 수 없어요")
        conversation = ConversationRepository(db).find_by_id(turn.conversation_id, current_user.id)
        _use_accent(voice_service, conversation.tts_accent)
        message = db.query(MessageModel).filter_by(
            id=message_id, conversation_id=turn.conversation_id,
        ).one()
        turn = StreamTurnStore(db).get(current_user.id, turn.id)
        turn_id, attempt_id = turn.id, turn.attempt_id
        text = message.content
        manifest = AudioCacheStore(db).manifest(message_id)
        audio_status = turn.audio_status

    if audio_status == "pending":
        raise _access_conflict("AUDIO_RETRY_IN_PROGRESS", "음성이 생성 중이에요")
    cache = cache_files()
    try:
        cached_audio = await cache.load(
            message_id, manifest, text, profile=getattr(voice_service, "audio_profile", None)
        ) if cache and manifest else None
    except OSError as error:
        logger.exception("Conversation audio cache read failed", extra={"message_id": message_id})
        raise HTTPException(status_code=503, detail={"code": "AUDIO_STORAGE_UNAVAILABLE",
                                                     "message": "음성 파일을 읽을 수 없어요"}) from error
    if cached_audio is not None:
        log_event("conversation.audio_cache.hit")
        replay_attempt_id = str(uuid4())

        async def cached_events():
            seq = 0
            yield event_line("audio_started", seq, turn_id, attempt_id,
                             assistant_message_id=message_id, audio_attempt_id=replay_attempt_id)
            seq += 1
            for index, (sentence, audio) in enumerate(cached_audio):
                yield event_line("audio_segment", seq, turn_id, attempt_id,
                                 assistant_message_id=message_id, audio_attempt_id=replay_attempt_id,
                                 segment_index=index, text=sentence, content_type=audio.content_type,
                                 format=audio.format, base64=audio.base64)
                seq += 1
            yield event_line("audio_completed", seq, turn_id, attempt_id,
                             assistant_message_id=message_id, audio_attempt_id=replay_attempt_id)

        return StreamingResponse(cached_events(), media_type="application/x-ndjson; charset=utf-8",
                                 headers={"Cache-Control": "no-store", "X-Accel-Buffering": "no"})

    lease_id = None
    log_event("conversation.audio_cache.miss")
    if cache:
        with SessionLocal() as db:
            lease_id = AudioCacheStore(db).claim(message_id, expected_manifest=manifest)
        if lease_id is None:
            raise _access_conflict("AUDIO_RETRY_IN_PROGRESS", "음성이 생성 중이에요")
    try:
        with SessionLocal() as db:
            turn = StreamTurnStore(db).retry_audio(user_id=current_user.id, turn_id=turn_id)
            audio_attempt_id = turn.audio_attempt_id
    except StreamTurnConflict as error:
        if lease_id:
            with SessionLocal() as db:
                AudioCacheStore(db).release(message_id, lease_id)
        raise _access_conflict(error.code, "음성 재시도 상태를 확인해 주세요") from error

    async def events():
        seq = 0
        finished = False
        cache_writer = new_writer(getattr(voice_service, "audio_profile", None))
        active_lease_id = lease_id
        try:
            yield event_line("audio_started", seq, turn_id, attempt_id,
                             assistant_message_id=str(assistant_message_id),
                             audio_attempt_id=audio_attempt_id)
            seq += 1
            for index, sentence in enumerate(completed_sentences(text)):
                if active_lease_id:
                    with SessionLocal() as db:
                        if not AudioCacheStore(db).renew(message_id, active_lease_id):
                            raise RuntimeError("Audio cache generation lease was replaced")
                        if not StreamTurnStore(db).renew_audio(turn_id, audio_attempt_id):
                            raise RuntimeError("Audio retry attempt was replaced")
                audio = await voice_service.synthesize_response(sentence)
                yield event_line("audio_segment", seq, turn_id, attempt_id,
                                 assistant_message_id=str(assistant_message_id),
                                 audio_attempt_id=audio_attempt_id, segment_index=index,
                                 text=sentence, content_type=audio.content_type,
                                 format=audio.format, base64=audio.base64)
                seq += 1
                if cache_writer is not None:
                    try:
                        await cache_writer.add(index, sentence, audio)
                    except Exception:
                        logger.exception("Stored answer audio cache write failed", extra={"turn_id": turn_id})
                        await cache_writer.abort()
                        cache_writer = None
            if cache_writer is not None:
                await persist_writer(cache_writer, message_id, text, lease_id=active_lease_id)
                cache_writer = None
                active_lease_id = None
            log_event("conversation.audio_cache.regenerated")
            with SessionLocal() as db:
                StreamTurnStore(db).complete_audio(turn_id, audio_attempt_id=audio_attempt_id)
            finished = True
            yield event_line("audio_completed", seq, turn_id, attempt_id,
                             assistant_message_id=str(assistant_message_id),
                             audio_attempt_id=audio_attempt_id)
        except Exception:
            logger.exception("Stored answer audio retry failed", extra={"turn_id": turn_id})
            with SessionLocal() as db:
                StreamTurnStore(db).complete_audio(
                    turn_id, error_code="AUDIO_FAILED", audio_attempt_id=audio_attempt_id,
                )
            finished = True
            yield event_line("audio_error", seq, turn_id, attempt_id,
                             assistant_message_id=str(assistant_message_id),
                             audio_attempt_id=audio_attempt_id, code="AUDIO_FAILED")
        finally:
            if cache_writer is not None:
                await cache_writer.abort()
            if active_lease_id:
                with SessionLocal() as db:
                    AudioCacheStore(db).release(message_id, active_lease_id)
            if not finished:
                with SessionLocal() as db:
                    StreamTurnStore(db).complete_audio(
                        turn_id, error_code="STREAM_DISCONNECTED", audio_attempt_id=audio_attempt_id,
                    )

    return StreamingResponse(events(), media_type="application/x-ndjson; charset=utf-8",
                             headers={"Cache-Control": "no-store", "X-Accel-Buffering": "no"})


@router.post(
    "/start/roleplay/",
    response_model=SuccessResponse[MultimodalConversationResponse],
)
async def start_roleplay_conversation(
    request: StartRoleplayRequest,
    current_user: ProfileModel = Depends(get_current_ai_profile),
    service: ConversationService = Depends(get_conversation_service),
    voice_service: VoiceService = Depends(get_voice_service),
):
    """롤플레이 대화 시작 (AI가 먼저 인사)"""
    try:
        if settings.conversation_access_enabled or getattr(current_user, "is_guest", False):
            service.assert_can_create(current_user.id)
        accent = _start_accent(request, voice_service)
        response = await service.start_roleplay_conversation(
            request.role_character,
            request.search_context,
            **({"tts_accent": accent} if accent != "us" else {}),
            user_id=current_user.id,
            language_context=ensure_language_context(getattr(current_user, "language", None)),
            nickname=getattr(current_user, "nickname", None),
        )
        _use_accent(voice_service, getattr(response, "tts_accent", "us"))
        audio, audio_error = await _synthesize_optional_audio(
            include_audio_response=request.include_audio_response,
            response_text=response.response,
            voice_service=voice_service,
        )
        data = MultimodalConversationResponse(
            **response.model_dump(),
            input_mode=VoiceInputMode.TEXT,
            transcript=None,
            audio=audio,
            audio_error=audio_error,
        )
        return SuccessResponse(data=data, message="롤플레이 대화가 시작되었습니다")
    except GuestTurnsFull as e:
        raise _guest_turns_conflict(e.message)
    except ConversationSlotsFull as e:
        raise _access_conflict("CONVERSATION_SLOTS_FULL", e.message)
    except RateLimitException as e:
        log_exception(e, status_code=429, error_code="RATE_LIMITED")
        raise HTTPException(status_code=status.HTTP_429_TOO_MANY_REQUESTS, detail=e.message)
    except ExternalAPIException as e:
        log_exception(e, status_code=502, error_code="EXTERNAL_API_FAILED")
        raise HTTPException(status_code=status.HTTP_502_BAD_GATEWAY, detail=e.message)
    except CreditsExhausted as e:
        raise _access_conflict("CONVERSATION_TURNS_FULL", e.message)
    except AppException as e:
        log_exception(e, status_code=400, error_code=type(e).__name__)
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=e.message)
    except HTTPException:
        raise
    except Exception as e:
        log_exception(e, status_code=500, error_code="UNHANDLED_EXCEPTION")
        raise HTTPException(status_code=status.HTTP_500_INTERNAL_SERVER_ERROR, detail=str(e))


@router.post("/{conversation_id}/message/", response_model=SuccessResponse[MessageResponse])
async def send_message(
    conversation_id: UUID,
    request: SendMessageRequest,
    current_user: ProfileModel = Depends(get_current_ai_profile),
    service: ConversationService = Depends(get_conversation_service),
):
    """메시지 전송"""
    try:
        response = await service.continue_conversation(
            str(conversation_id), request.message, user_id=current_user.id,
            nickname=getattr(current_user, "nickname", None),
        )
        return SuccessResponse(data=response)
    except PreviousTurnUnresolved as e:
        raise _access_conflict("PREVIOUS_TURN_UNRESOLVED", e.message)
    except GuestTurnsFull as e:
        raise _guest_turns_conflict(e.message)
    except ConversationTurnsFull as e:
        raise _access_conflict("CONVERSATION_TURNS_FULL", e.message)
    except ConversationLocked as e:
        raise _access_conflict("CONVERSATION_LOCKED", e.message)
    except RateLimitException as e:
        log_exception(e, status_code=429, error_code="RATE_LIMITED")
        raise HTTPException(status_code=status.HTTP_429_TOO_MANY_REQUESTS, detail=e.message)
    except NotFoundException as e:
        log_exception(e, status_code=404, error_code="NOT_FOUND")
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=e.message)
    except CreditsExhausted as e:
        raise _access_conflict("CONVERSATION_TURNS_FULL", e.message)
    except AppException as e:
        log_exception(e, status_code=400, error_code=type(e).__name__)
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=e.message)
    except Exception as e:
        log_exception(e, status_code=500, error_code="UNHANDLED_EXCEPTION")
        raise HTTPException(status_code=status.HTTP_500_INTERNAL_SERVER_ERROR, detail=str(e))


@router.post(
    "/{conversation_id}/turn/",
    response_model=SuccessResponse[MultimodalMessageResponse],
    openapi_extra={"requestBody": TURN_REQUEST_BODY_OPENAPI},
)
async def send_multimodal_turn(
    conversation_id: UUID,
    http_request: Request,
    current_user: ProfileModel = Depends(get_current_ai_profile),
    service: ConversationService = Depends(get_conversation_service),
    voice_service: VoiceService = Depends(get_voice_service),
):
    """텍스트 또는 음성 파일로 대화 이어가기"""
    try:
        if settings.conversation_access_enabled or getattr(current_user, "is_guest", False):
            service.assert_can_send(str(conversation_id), current_user.id)
        text, include_audio_response, audio_file = await _parse_turn_input(http_request)
        language, prompt = (
            service.get_transcription_context(str(conversation_id), current_user.id)
            if audio_file else (None, None)
        )
        input_mode, user_text = await voice_service.resolve_input_text(
            text=text,
            audio_file=audio_file,
            language=language,
            prompt=prompt,
        )
        if isinstance(voice_service, VoiceService):
            _use_accent(voice_service, service.get_conversation(str(conversation_id), current_user.id).tts_accent)
        response = await service.continue_conversation(
            str(conversation_id),
            user_text,
            user_id=current_user.id,
            nickname=getattr(current_user, "nickname", None),
        )
        audio, audio_error = await _synthesize_optional_audio(
            include_audio_response=include_audio_response,
            response_text=response.response,
            voice_service=voice_service,
        )
        data = MultimodalMessageResponse(
            **response.model_dump(),
            input_mode=input_mode,
            transcript=user_text,
            audio=audio,
            audio_error=audio_error,
        )
        return SuccessResponse(data=data)
    except ValidationError as e:
        raise _validation_error_response(e)
    except PreviousTurnUnresolved as e:
        raise _access_conflict("PREVIOUS_TURN_UNRESOLVED", e.message)
    except GuestTurnsFull as e:
        raise _guest_turns_conflict(e.message)
    except ConversationTurnsFull as e:
        raise _access_conflict("CONVERSATION_TURNS_FULL", e.message)
    except ConversationLocked as e:
        raise _access_conflict("CONVERSATION_LOCKED", e.message)
    except RateLimitException as e:
        log_exception(e, status_code=429, error_code="RATE_LIMITED")
        raise HTTPException(status_code=status.HTTP_429_TOO_MANY_REQUESTS, detail=e.message)
    except ExternalAPIException as e:
        log_exception(e, status_code=502, error_code="EXTERNAL_API_FAILED")
        raise HTTPException(status_code=status.HTTP_502_BAD_GATEWAY, detail=e.message)
    except NotFoundException as e:
        log_exception(e, status_code=404, error_code="NOT_FOUND")
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=e.message)
    except CreditsExhausted as e:
        raise _access_conflict("CONVERSATION_TURNS_FULL", e.message)
    except AppException as e:
        log_exception(e, status_code=400, error_code=type(e).__name__)
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=e.message)
    except HTTPException:
        raise
    except Exception as e:
        log_exception(e, status_code=500, error_code="UNHANDLED_EXCEPTION")
        raise HTTPException(status_code=status.HTTP_500_INTERNAL_SERVER_ERROR, detail=str(e))


@router.get("/unread/", response_model=SuccessResponse[UnreadReplies])
def get_unread_replies(
    current_user: AuthenticatedUser = Depends(get_current_user),
    service: ConversationService = Depends(get_conversation_service),
):
    """미확인 AI 답변 수를 반환해요. 읽음 처리하면 집계에서 제외해요."""
    return SuccessResponse(data=service.get_unread_replies(current_user.id))


@router.post("/{conversation_id}/read/", response_model=SuccessResponse[UnreadReplies])
def read_replies(
    conversation_id: UUID,
    body: ReadRepliesRequest,
    current_user: AuthenticatedUser = Depends(get_current_user),
    service: ConversationService = Depends(get_conversation_service),
):
    try:
        return SuccessResponse(data=service.mark_replies_read(
            str(conversation_id), current_user.id, [str(value) for value in body.message_ids],
        ))
    except NotFoundException as error:
        raise HTTPException(status_code=404, detail=error.message)
    except ConversationLocked as error:
        raise _access_conflict("CONVERSATION_LOCKED", error.message)


@router.get("/access/", response_model=SuccessResponse[ConversationAccess])
def get_conversation_access(
    current_user: AuthenticatedUser = Depends(get_current_user),
    service: ConversationService = Depends(get_conversation_service),
):
    """계정의 새 대화 생성 권한을 반환해요."""
    with latency_span("handler", operation="access_summary"):
        return SuccessResponse(data=ConversationAccess(**service.get_access(current_user.id)))


@router.get("/{conversation_id}/access/", response_model=SuccessResponse[ConversationTurnAccess])
def get_conversation_turn_access(
    conversation_id: UUID,
    current_user: AuthenticatedUser = Depends(get_current_user),
    service: ConversationService = Depends(get_conversation_service),
):
    """대화별 사용자 발화 한도를 반환해요."""
    try:
        with latency_span("handler", operation="turn_access"):
            return SuccessResponse(
                data=ConversationTurnAccess(**service.get_turn_access(str(conversation_id), current_user.id))
            )
    except NotFoundException as e:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=e.message)


@router.get("/", response_model=SuccessResponse[PaginatedConversations])
def get_conversations(
    limit: int = Query(50, ge=1, le=100),
    offset: int = Query(0, ge=0),
    current_user: AuthenticatedUser = Depends(get_current_user),
    service: ConversationService = Depends(get_conversation_service),
):
    """대화 목록 조회"""
    try:
        with latency_span("handler", operation="conversation_list"):
            conversations = service.get_conversations(current_user.id, limit, offset)
            return SuccessResponse(data=conversations)
    except CreditsExhausted as e:
        raise _access_conflict("CONVERSATION_TURNS_FULL", e.message)
    except AppException as e:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=e.message)


@router.get("/{conversation_id}/", response_model=SuccessResponse[Conversation])
def get_conversation(
    conversation_id: UUID,
    current_user: AuthenticatedUser = Depends(get_current_user),
    service: ConversationService = Depends(get_conversation_service),
):
    """대화 조회"""
    try:
        conversation = service.get_conversation(str(conversation_id), current_user.id)
        return SuccessResponse(data=conversation)
    except NotFoundException as e:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=e.message)
    except CreditsExhausted as e:
        raise _access_conflict("CONVERSATION_TURNS_FULL", e.message)
    except AppException as e:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=e.message)


@router.get("/{conversation_id}/messages/", response_model=SuccessResponse[PaginatedMessages])
def get_messages(
    conversation_id: UUID,
    limit: int = Query(50, ge=1, le=100),
    offset: int = Query(0, ge=0),
    current_user: AuthenticatedUser = Depends(get_current_user),
    service: ConversationService = Depends(get_conversation_service),
):
    """메시지 목록 조회"""
    try:
        with latency_span("handler", operation="message_list"):
            messages = service.get_messages(str(conversation_id), current_user.id, limit, offset)
            return SuccessResponse(data=messages)
    except NotFoundException as e:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=e.message)
    except CreditsExhausted as e:
        raise _access_conflict("CONVERSATION_TURNS_FULL", e.message)
    except AppException as e:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=e.message)


@router.put("/{conversation_id}/end/", response_model=SuccessResponse[dict])
def end_conversation(
    conversation_id: UUID,
    current_user: AuthenticatedUser = Depends(get_current_user),
    service: ConversationService = Depends(get_conversation_service),
):
    """대화 종료"""
    try:
        service.end_conversation(str(conversation_id), current_user.id)
        return SuccessResponse(data={}, message="대화가 종료되었습니다")
    except NotFoundException as e:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=e.message)
    except CreditsExhausted as e:
        raise _access_conflict("CONVERSATION_TURNS_FULL", e.message)
    except AppException as e:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=e.message)


@router.put("/{conversation_id}/title/", response_model=SuccessResponse[dict])
def update_conversation_title(
    conversation_id: UUID,
    request: UpdateTitleRequest,
    current_user: AuthenticatedUser = Depends(get_current_user),
    service: ConversationService = Depends(get_conversation_service),
):
    """대화 제목 수정"""
    try:
        service.update_conversation_title(str(conversation_id), request.title, current_user.id)
        return SuccessResponse(data={}, message="대화 제목이 수정되었습니다")
    except NotFoundException as e:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=e.message)
    except CreditsExhausted as e:
        raise _access_conflict("CONVERSATION_TURNS_FULL", e.message)
    except AppException as e:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=e.message)


@router.delete("/{conversation_id}/", response_model=SuccessResponse[dict])
def delete_conversation(
    conversation_id: UUID,
    current_user: AuthenticatedUser = Depends(get_current_user),
    service: ConversationService = Depends(get_conversation_service),
):
    """대화 삭제"""
    try:
        audio_message_ids = service.repository.delete_by_id(str(conversation_id), current_user.id)
        cache = cache_files()
        if cache:
            for message_id in audio_message_ids:
                try:
                    cache.delete_message(message_id)
                except (ValueError, OSError):
                    logger.exception("Conversation audio cache deletion failed", extra={"message_id": message_id})
        return SuccessResponse(data={}, message="대화가 삭제되었습니다")
    except StreamTurnConflict as e:
        raise _access_conflict(e.code, '답변 생성이 끝난 뒤 삭제해 주세요')
    except NotFoundException as e:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=e.message)
    except CreditsExhausted as e:
        raise _access_conflict("CONVERSATION_TURNS_FULL", e.message)
    except AppException as e:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=e.message)


@router.get("/messages/{message_id}/grammar-feedback/stream")
async def stream_grammar_feedback(
    message_id: UUID,
    current_user: AuthenticatedUser = Depends(get_current_user_from_token_param),
    service: ConversationService = Depends(get_conversation_service),
):
    """선택적 SSE 문법 피드백 스트리밍 (토큰은 쿼리 파라미터로 전달)"""
    try:
        service.repository.ensure_message_belongs_to_user(str(message_id), current_user.id)
    except NotFoundException as exc:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=exc.message)

    async def event_generator():
        """SSE 이벤트 생성기"""
        max_wait_seconds = 20  # 최대 20초 대기
        check_interval = 1
        elapsed = 0

        try:
            while elapsed < max_wait_seconds:
                # DB에서 문법 피드백 조회
                from domains.grammar.repository import GrammarRepository
                from database import get_db

                # DB 세션을 컨텍스트 매니저로 관리하여 자동으로 닫기
                db = next(get_db())
                try:
                    grammar_repo = GrammarRepository(db)

                    try:
                        feedback = grammar_repo.find_by_message_id(str(message_id))
                        # 문법 피드백 발견 - JSON으로 변환하여 전송
                        from domains.grammar.schemas import GrammarFeedback
                        feedback_data = GrammarFeedback.model_validate(feedback).model_dump_json()
                        yield f"data: {feedback_data}\n\n"
                        break
                    except NotFoundException:
                        # 아직 생성 중 - 정상적인 대기 상태, 계속 polling
                        pass
                finally:
                    # DB 세션 명시적으로 닫기
                    db.close()

                # 아직 없으면 대기
                await asyncio.sleep(check_interval)
                elapsed += check_interval

            # 타임아웃 또는 완료 후 연결 종료
            if elapsed >= max_wait_seconds:
                # 타임아웃 - 빈 응답 전송
                logger.warning(f"Grammar feedback timeout for message {message_id} after {max_wait_seconds}s")
                timeout_data = {'timeout': True}
                yield f"data: {json.dumps(timeout_data)}\n\n"

        except Exception as e:
            # NotFoundException이 아닌 실제 에러만 여기서 처리
            log_exception(e, status_code=500, error_code="SSE_STREAM_ERROR")
            error_data = {'error': str(e)}
            yield f"data: {json.dumps(error_data)}\n\n"

    return StreamingResponse(
        event_generator(),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "Connection": "keep-alive",
            "X-Accel-Buffering": "no",  # Nginx 버퍼링 비활성화
        }
    )
