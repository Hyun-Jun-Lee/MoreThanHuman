from datetime import date, datetime, timezone
import secrets
from typing import Annotated, Literal
from uuid import UUID

from fastapi import APIRouter, Depends, Header, HTTPException, Query, Request, Response
from pydantic import BaseModel, ConfigDict, Field, ValidationError, field_validator
from sqlalchemy.orm import Session

from config import get_settings
from database import get_db
from domains.admin.analytics import dashboard
from domains.admin.chats import list_chats, read_chat
from domains.admin.access import (
    AdminAccessDenied, AdminAccessLocked, AdminAccessService, AdminCodeUnavailable,
    attempt_key, clear_session_cookie, cookie_name, set_session_cookie,
)
from domains.admin.models import AdminAccessSessionModel
from domains.admin.service import AdminEntitlementService
from domains.admin.catalog import (
    CatalogConflict, archive_snack, archive_topic, list_snacks, list_topics,
    update_snack, update_topic,
)
from domains.language_snacks.lock import SnackError
from domains.auth.models import ProfileModel
from shared.types import SuccessResponse

router = APIRouter(prefix="/api/admin/users", tags=["admin"])
access_router = APIRouter(prefix="/api/admin/access", tags=["admin"])
catalog_router = APIRouter(prefix="/api/admin/catalog", tags=["admin"])


class AdminCodeRequest(BaseModel):
    code: str


class ManualEntitlementRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    request_id: UUID
    resource_kind: Literal['slots', 'turns']
    quantity: int = Field(gt=0)


class TopicEditRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    expected_version: str = Field(pattern=r"^[0-9a-f]{64}$")
    text: str
    first_question: str | None
    prep_card: dict | None


class SnackEditRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    expected_version: str = Field(pattern=r"^[0-9a-f]{64}$")
    knowledge_summary: str
    payload: dict


class ArchiveCatalogRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    expected_version: str = Field(pattern=r"^[0-9a-f]{64}$")


def get_access_session(request: Request, db: Session = Depends(get_db)) -> AdminAccessSessionModel:
    session = AdminAccessService(db).session(request.cookies.get(cookie_name()))
    if session is None:
        raise HTTPException(status_code=401, detail="Admin access session required")
    return session


def require_admin(session: AdminAccessSessionModel = Depends(get_access_session)) -> AdminAccessSessionModel:
    return session


def check_csrf(request: Request, row: AdminAccessSessionModel, supplied: str | None) -> None:
    origin = request.headers.get("origin")
    if origin is not None and origin.rstrip("/") != get_settings().admin_public_origin.rstrip("/"):
        raise HTTPException(status_code=403, detail="Invalid request origin")
    if not supplied or not secrets.compare_digest(supplied, row.csrf_token):
        raise HTTPException(status_code=403, detail="Invalid CSRF token")


def require_admin_write(
    request: Request,
    session: AdminAccessSessionModel = Depends(get_access_session),
    csrf_token: str | None = Header(default=None, alias="X-CSRF-Token"),
) -> AdminAccessSessionModel:
    check_csrf(request, session, csrf_token)
    return session


def get_admin_service(db: Session = Depends(get_db)) -> AdminEntitlementService:
    return AdminEntitlementService(db)


@router.get("/{user_id}/chats/")
def admin_chats(user_id: UUID, _admin: Annotated[AdminAccessSessionModel, Depends(require_admin)],
                service: Annotated[AdminEntitlementService, Depends(get_admin_service)],
                offset: int = Query(0, ge=0), limit: int = Query(30, ge=1, le=100)):
    _target(service, user_id)
    return SuccessResponse(data=list_chats(service.db, str(user_id), offset, limit))


@router.get("/{user_id}/chats/{chat_id}/")
def admin_chat_messages(user_id: UUID, chat_id: UUID, admin: Annotated[AdminAccessSessionModel, Depends(require_admin)],
                        db: Annotated[Session, Depends(get_db)], offset: int = Query(0, ge=0),
                        limit: int = Query(50, ge=1, le=100)):
    result = read_chat(db, str(user_id), str(chat_id), f"session:{admin.token_hash}", offset, limit)
    if result is None:
        raise HTTPException(404, "대화를 찾을 수 없어요.")
    return SuccessResponse(data=result)


@catalog_router.get("/topics/")
def admin_topics(
    _admin: Annotated[AdminAccessSessionModel, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
    native_language: Literal["en", "ko"] | None = None,
    target_language: Literal["en", "ko"] | None = None,
    archived: bool | None = None,
    limit: int = Query(default=20, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
):
    return SuccessResponse(data=list_topics(db, native_language=native_language,
        target_language=target_language, archived=archived, limit=limit, offset=offset))


@catalog_router.get("/snacks/")
def admin_snacks(
    _admin: Annotated[AdminAccessSessionModel, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
    content_language: Literal["en", "ko"] | None = None,
    content_type: Literal["regional_variant", "usage_contrast", "homonym", "register_contrast", "collocation", "idiomatic_expression"] | None = None,
    status: Literal["reserved", "draft", "published", "archived"] | None = None,
    limit: int = Query(default=20, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
):
    return SuccessResponse(data=list_snacks(db, content_language=content_language,
        content_type=content_type, status=status, limit=limit, offset=offset))


@catalog_router.patch("/topics/{topic_id}/")
def edit_admin_topic(
    topic_id: UUID,
    payload: TopicEditRequest,
    _admin: Annotated[AdminAccessSessionModel, Depends(require_admin_write)],
    db: Annotated[Session, Depends(get_db)],
):
    try:
        result = update_topic(db, str(topic_id), expected_version=payload.expected_version,
            text=payload.text, first_question=payload.first_question, prep_card=payload.prep_card)
    except CatalogConflict as exc:
        raise HTTPException(409, str(exc)) from exc
    except ValueError as exc:
        raise HTTPException(422, str(exc)) from exc
    if result is None:
        raise HTTPException(404, "주제를 찾을 수 없어요.")
    return SuccessResponse(data=result)


@catalog_router.delete("/topics/{topic_id}/")
def delete_admin_topic(
    topic_id: UUID,
    payload: ArchiveCatalogRequest,
    _admin: Annotated[AdminAccessSessionModel, Depends(require_admin_write)],
    db: Annotated[Session, Depends(get_db)],
):
    try:
        result = archive_topic(db, str(topic_id), expected_version=payload.expected_version)
    except CatalogConflict as exc:
        raise HTTPException(409, str(exc)) from exc
    if result is None:
        raise HTTPException(404, "주제를 찾을 수 없어요.")
    return SuccessResponse(data=result)


@catalog_router.patch("/snacks/{snack_id}/")
def edit_admin_snack(
    snack_id: UUID,
    payload: SnackEditRequest,
    _admin: Annotated[AdminAccessSessionModel, Depends(require_admin_write)],
    db: Annotated[Session, Depends(get_db)],
):
    try:
        result = update_snack(db, str(snack_id), expected_version=payload.expected_version,
            knowledge_summary=payload.knowledge_summary, payload=payload.payload)
    except CatalogConflict as exc:
        raise HTTPException(409, str(exc)) from exc
    except ValidationError as exc:
        raise HTTPException(422, "스낵 본문과 지식 식별자가 일치하는지 확인해 주세요.") from exc
    except SnackError as exc:
        raise HTTPException(exc.status_code, exc.code) from exc
    if result is None:
        raise HTTPException(404, "스낵을 찾을 수 없어요.")
    return SuccessResponse(data=result)


@catalog_router.delete("/snacks/{snack_id}/")
def delete_admin_snack(
    snack_id: UUID,
    payload: ArchiveCatalogRequest,
    _admin: Annotated[AdminAccessSessionModel, Depends(require_admin_write)],
    db: Annotated[Session, Depends(get_db)],
):
    try:
        result = archive_snack(db, str(snack_id), expected_version=payload.expected_version)
    except CatalogConflict as exc:
        raise HTTPException(409, str(exc)) from exc
    except SnackError as exc:
        raise HTTPException(exc.status_code, exc.code) from exc
    if result is None:
        raise HTTPException(404, "스낵을 찾을 수 없어요.")
    return SuccessResponse(data=result)


def _verify_code(
    db: Session, code: str, request: Request, response: Response,
) -> SuccessResponse:
    try:
        row, token = AdminAccessService(db).verify_code(
            code, attempt_key(request), previous_token=request.cookies.get(cookie_name()),
        )
    except AdminCodeUnavailable as exc:
        raise HTTPException(status_code=503, detail="Admin code is not configured") from exc
    except AdminAccessLocked as exc:
        raise HTTPException(status_code=429, detail="Try again later") from exc
    except AdminAccessDenied as exc:
        raise HTTPException(status_code=403, detail="Invalid admin code") from exc
    set_session_cookie(response, token)
    return SuccessResponse(data={"verified": True, "csrf_token": row.csrf_token,
                                 "expires_at": row.expires_at})


@access_router.post("/verify/")
def verify_access(
    payload: AdminCodeRequest,
    request: Request,
    response: Response,
    db: Session = Depends(get_db),
):
    return _verify_code(db, payload.code, request, response)


@access_router.get("/status/")
def access_status(session: AdminAccessSessionModel = Depends(get_access_session)):
    return SuccessResponse(data={"verified": True,
                                 "csrf_token": session.csrf_token, "expires_at": session.expires_at})


@access_router.post("/logout/")
def logout_access(
    request: Request,
    response: Response,
    session: AdminAccessSessionModel = Depends(get_access_session),
    csrf_token: str | None = Header(default=None, alias="X-CSRF-Token"),
    db: Session = Depends(get_db),
):
    check_csrf(request, session, csrf_token)
    AdminAccessService(db).logout(session)
    clear_session_cookie(response)
    return SuccessResponse(data={"logged_out": True})


def _target(service: AdminEntitlementService, user_id: UUID) -> ProfileModel:
    profile = service.user(str(user_id))
    if profile is None:
        raise HTTPException(status_code=404, detail="User not found")
    return profile


@router.get("/")
def list_users(
    _admin: Annotated[AdminAccessSessionModel, Depends(require_admin)],
    service: Annotated[AdminEntitlementService, Depends(get_admin_service)],
    q: str | None = Query(default=None, max_length=255),
    is_admin: bool | None = Query(default=None),
    is_guest: bool | None = None,
    has_purchase: bool | None = None,
    sort: Literal["newest", "oldest", "usage"] = "newest",
    start: date | None = None,
    end: date | None = None,
    metric: Literal["conversation", "purchase"] | None = None,
    summary: bool = False,
    limit: int = Query(default=50, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
):
    try:
        data = service.list_users(q=q, is_admin=is_admin, limit=limit, offset=offset,
                                  is_guest=is_guest, has_purchase=has_purchase, sort=sort,
                                  start=start, end=end, metric=metric, summary=summary)
    except ValueError as exc:
        raise HTTPException(422, str(exc)) from exc
    return SuccessResponse(data=data)


@router.get("/analytics/")
def user_analytics(
    _admin: Annotated[AdminAccessSessionModel, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
    start: date | None = None,
    end: date | None = None,
):
    try:
        return SuccessResponse(data=dashboard(db, start, end, datetime.utcnow()))
    except ValueError as exc:
        raise HTTPException(422, str(exc)) from exc


@router.get("/{user_id}/")
def get_user(
    user_id: UUID,
    _admin: Annotated[AdminAccessSessionModel, Depends(require_admin)],
    service: Annotated[AdminEntitlementService, Depends(get_admin_service)],
):
    return SuccessResponse(data=service.user_detail(_target(service, user_id)))


@router.get("/{user_id}/entitlement/")
def get_entitlement(
    user_id: UUID,
    _admin: Annotated[AdminAccessSessionModel, Depends(require_admin)],
    service: Annotated[AdminEntitlementService, Depends(get_admin_service)],
):
    return SuccessResponse(data=service.entitlement_detail(_target(service, user_id)))


@router.get("/{user_id}/purchases/")
def get_purchases(
    user_id: UUID,
    _admin: Annotated[AdminAccessSessionModel, Depends(require_admin)],
    service: Annotated[AdminEntitlementService, Depends(get_admin_service)],
    limit: int = Query(default=20, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
):
    profile = _target(service, user_id)
    return SuccessResponse(data=service.purchases(profile, limit=limit, offset=offset))


@router.get("/{user_id}/manual-entitlement/history/")
def get_history(
    user_id: UUID,
    _admin: Annotated[AdminAccessSessionModel, Depends(require_admin)],
    service: Annotated[AdminEntitlementService, Depends(get_admin_service)],
    limit: int = Query(default=50, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
):
    _target(service, user_id)
    return SuccessResponse(data=service.history(str(user_id), limit=limit, offset=offset))


@router.put("/{user_id}/manual-entitlement/")
def put_manual(
    user_id: UUID,
    request: ManualEntitlementRequest,
    _admin: Annotated[AdminAccessSessionModel, Depends(require_admin_write)],
    service: Annotated[AdminEntitlementService, Depends(get_admin_service)],
):
    try:
        result = service.put_manual(str(user_id), str(request.request_id), request.resource_kind, request.quantity)
    except ValueError as exc:
        raise HTTPException(status_code=409, detail=str(exc)) from exc
    if result is None:
        raise HTTPException(status_code=404, detail="User not found")
    return SuccessResponse(data=result)


@router.delete("/{user_id}/manual-entitlement/{grant_id}/")
def delete_manual(
    user_id: UUID,
    grant_id: UUID,
    _admin: Annotated[AdminAccessSessionModel, Depends(require_admin_write)],
    service: Annotated[AdminEntitlementService, Depends(get_admin_service)],
):
    result = service.delete_manual(str(user_id), str(grant_id))
    if result is None:
        raise HTTPException(status_code=404, detail="User not found")
    return SuccessResponse(data=result)
