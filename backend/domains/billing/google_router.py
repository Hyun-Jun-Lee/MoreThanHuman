"""Play 구매 v3.3: 슬롯 동봉 대화권과 인증된 Pub/Sub 알림 API예요."""
import base64
import hashlib
import json

from fastapi import APIRouter, Depends, Header, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session

from config import get_settings
from database import get_db
from domains.auth.dependencies import get_current_member_profile
from domains.auth.models import ProfileModel
from domains.billing.google_play import GooglePlayGateway, PlayConfigurationError, PlayUnavailable, PlayVerificationError, verify_push_authorization
from domains.billing.google_service import GoogleBillingService
from domains.billing.service import PurchaseOwnedByAnotherAccount
from shared.billing_models import PurchaseNotificationModel
from shared.types import SuccessResponse

router = APIRouter(prefix='/google')


class PlayVerifyRequest(BaseModel):
    purchase_token: str = Field(min_length=1, max_length=10000)


class PushMessage(BaseModel):
    messageId: str = Field(min_length=1, max_length=256)
    data: str = Field(min_length=1, max_length=30000)


class PushRequest(BaseModel):
    message: PushMessage


def get_google_service(db: Session = Depends(get_db)):
    try:
        return GoogleBillingService(db, GooglePlayGateway(get_settings()))
    except PlayConfigurationError as exc:
        raise HTTPException(503, 'Google Play 결제가 아직 준비되지 않았어요') from exc


@router.post('/account/')
def purchase_account(user: ProfileModel = Depends(get_current_member_profile), service=Depends(get_google_service)):
    return SuccessResponse(data={'account_id': service.account_id(user.id)})


@router.post('/verify/')
def verify(payload: PlayVerifyRequest, user: ProfileModel = Depends(get_current_member_profile), service=Depends(get_google_service)):
    try:
        return SuccessResponse(data=service.verify(payload.purchase_token, user.id))
    except PurchaseOwnedByAnotherAccount as exc:
        raise HTTPException(409, {'code': 'PURCHASE_ACCOUNT_CONFLICT', 'message': str(exc)}) from exc
    except PlayVerificationError as exc:
        raise HTTPException(400, {'code': 'INVALID_GOOGLE_PURCHASE', 'message': str(exc)}) from exc
    except PlayUnavailable as exc:
        raise HTTPException(503, {'code': 'GOOGLE_UNAVAILABLE', 'message': 'Google 구매 확인을 다시 시도해 주세요'}) from exc


@router.post('/notifications/')
def notification(payload: PushRequest, authorization: str = Header(default=''), service=Depends(get_google_service)):
    settings = get_settings()
    try:
        verify_push_authorization(authorization, settings)
    except PlayConfigurationError as exc:
        raise HTTPException(503, 'Pub/Sub 설정이 필요해요') from exc
    except PlayVerificationError as exc:
        raise HTTPException(401, 'Invalid Pub/Sub identity') from exc
    try:
        data = json.loads(base64.b64decode(payload.message.data, validate=True))
        if data.get('packageName') != settings.google_play_package_name:
            raise ValueError('Wrong package')
        notice = data.get('oneTimeProductNotification') or data.get('voidedPurchaseNotification')
        if notice is None and 'testNotification' not in data:
            raise ValueError('Unsupported notification')
        token = notice['purchaseToken'] if notice is not None else None
        if token is not None and (not isinstance(token, str) or not 1 <= len(token) <= 10000):
            raise ValueError('Invalid token')
    except (ValueError, TypeError, KeyError, AttributeError) as exc:
        raise HTTPException(400, 'Invalid Play notification') from exc
    db = service.db
    identifier = hashlib.sha256(('google:' + payload.message.messageId).encode()).hexdigest()
    if db.get(PurchaseNotificationModel, identifier):
        return {'success': True}
    try:
        if token:
            # 알림 내용으로 지급·환불을 단정하지 않고 Google에서 재조회해요.
            service.verify(token)
        from sqlalchemy.dialects.postgresql import insert as pg_insert
        from sqlalchemy.dialects.sqlite import insert as sqlite_insert
        insert = pg_insert if db.get_bind().dialect.name == 'postgresql' else sqlite_insert
        db.execute(insert(PurchaseNotificationModel).values(notification_uuid=identifier,
            notification_type='GOOGLE_RTDN').on_conflict_do_nothing())
        db.commit()
        return {'success': True}
    except (PlayUnavailable, PlayVerificationError, PurchaseOwnedByAnotherAccount) as exc:
        db.rollback()
        raise HTTPException(503, 'Play notification will be retried') from exc
