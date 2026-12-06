"""Play 검증, 멱등 지급, 영속 소비 작업과 환불을 연결해요."""
import base64
import hashlib
import hmac
from datetime import datetime, timedelta

from cryptography.fernet import Fernet
from sqlalchemy.orm import Session
from sqlalchemy.orm.exc import NoResultFound

from domains.auth.models import AccountDeletionModel
from domains.billing.google_play import PlayUnavailable, PlayVerificationError
from domains.billing.products import PRODUCTS
from domains.billing.service import PurchaseOwnedByAnotherAccount
from shared.billing_models import GoogleAccountModel, GooglePurchaseModel, PurchaseDeliveryModel, CreditLotModel
from shared.billing_tombstones import find_tombstone, keyring, remember
from shared.credit_ledger import CreditLedger
from shared.subscription import entitlement_for_user


def transaction_key(token: str) -> str:
    return 'google:' + hashlib.sha256(token.encode()).hexdigest()


def _cipher(version: str) -> Fernet:
    _, keys = keyring()
    secret = hmac.new(keys[version].encode(), b'google-purchase-token-encryption', hashlib.sha256).digest()
    return Fernet(base64.urlsafe_b64encode(secret))


def decrypt_job(job: GooglePurchaseModel) -> str:
    return _cipher(job.key_version).decrypt(job.encrypted_token.encode()).decode()


class GoogleBillingService:
    def __init__(self, db: Session, gateway):
        self.db = db
        self.gateway = gateway

    def account_id(self, user_id: str) -> str:
        version, keys = keyring()
        profile = CreditLedger(self.db).lock(user_id)
        if profile.is_guest or find_tombstone(self.db, 'account', user_id) or self.db.query(AccountDeletionModel).filter_by(user_id=user_id).first():
            self.db.rollback()
            raise PurchaseOwnedByAnotherAccount('회원 계정으로 구매해 주세요')
        row = self.db.query(GoogleAccountModel).filter_by(user_id=user_id, key_version=version).one_or_none()
        if row is None:
            account = hmac.new(keys[version].encode(), f'google-account:{user_id}'.encode(), hashlib.sha256).hexdigest()
            row = GoogleAccountModel(account_id=account, user_id=user_id, key_version=version)
            self.db.add(row)
        account = row.account_id
        self.db.commit()
        return account

    def verify(self, token: str, user_id: str | None = None) -> dict:
        tx = self.gateway.lookup(token)
        key = transaction_key(token)
        try:
            mapping = self.db.get(GoogleAccountModel, tx.account)
            deleted = find_tombstone(self.db, 'google_account', tx.account)
            if deleted:
                remember(self.db, 'transaction', key, 'deleted')
                if tx.state == 'PURCHASED' and not tx.refunded:
                    self._save_job(key, token, tx.product, None, tx.consumed)
                else:
                    self._close_job(key, 'revoked')
                self.db.commit()
                consumed = tx.consumed or (tx.state == 'PURCHASED' and not tx.refunded
                    and self._consume(key, token, tx.product))
                return {'delivery_status': 'deleted', 'terminal': True, 'consumed': consumed}
            if mapping is None or (user_id is not None and mapping.user_id != user_id):
                raise PurchaseOwnedByAnotherAccount('원래 구매한 tomatalk 계정으로 로그인해 주세요')
            owner = mapping.user_id
            try:
                profile = CreditLedger(self.db).lock(owner)
            except NoResultFound as exc:
                raise PurchaseOwnedByAnotherAccount('구매 계정을 찾을 수 없어요') from exc
            # 삭제와 지급은 같은 profile 잠금을 사용해요.
            if profile.is_guest or find_tombstone(self.db, 'account', owner) or self.db.query(AccountDeletionModel).filter_by(user_id=owner).first():
                raise PurchaseOwnedByAnotherAccount('이 계정에는 구매를 지급할 수 없어요')
            if tx.state == 'PENDING':
                self.db.commit()
                return {'delivery_status': 'pending', 'terminal': False, 'consumed': False}
            record = self.db.get(PurchaseDeliveryModel, key)
            if record and (record.user_id != owner or record.provider != 'google' or record.product_id != tx.product):
                raise PurchaseOwnedByAnotherAccount('구매 귀속 정보가 일치하지 않아요')
            blocked = find_tombstone(self.db, 'transaction', key)
            revoked = tx.state == 'CANCELLED' or tx.refunded or blocked is not None
            kind, quantity = PRODUCTS[tx.product]
            if record is None:
                record = PurchaseDeliveryModel(transaction_id=key, provider='google', user_id=owner,
                    product_id=tx.product, environment='Sandbox' if tx.test else 'Production',
                    resource_kind=kind, quantity=quantity, status='revoked' if revoked else 'granted')
                self.db.add(record)
                self.db.flush()
                if not revoked:
                    turns = quantity * 10 if kind == 'slots' else quantity
                    CreditLedger(self.db).grant_turns(profile, turns, source='google', source_key=key)
            if revoked:
                self._revoke(profile, record)
            if record.status == 'granted':
                self._save_job(key, token, tx.product, owner, tx.consumed)
            else:
                self._close_job(key, 'revoked')
            result = {**entitlement_for_user(self.db, owner), 'delivery_status': record.status,
                      'terminal': True, 'consumed': tx.consumed}
            self.db.commit()
            if result['delivery_status'] == 'granted' and not tx.consumed:
                result['consumed'] = self._consume(key, token, tx.product)
            return result
        except Exception:
            self.db.rollback()
            raise

    def _save_job(self, key, token, product, user, consumed):
        job = self.db.get(GooglePurchaseModel, key)
        if user is None and consumed:
            if job is not None:
                self.db.delete(job)
            return
        if job is None:
            version, _ = keyring()
            job = GooglePurchaseModel(transaction_id=key, product_id=product, user_id=user,
                key_version=version, encrypted_token=_cipher(version).encrypt(token.encode()).decode())
            self.db.add(job)
        if consumed:
            job.status = 'consumed'
            job.encrypted_token = None
        self.db.flush()

    def _consume(self, key, token, product) -> bool:
        job = self.db.get(GooglePurchaseModel, key)
        if job is None or job.status == 'revoked':
            self.db.commit()
            return False
        if job.status == 'consumed':
            self.db.commit()
            return True
        self.db.commit()  # Google 호출 중 DB 잠금을 보유하지 않아요.
        try:
            self.gateway.consume(token, product)
        except (PlayUnavailable, PlayVerificationError):
            # 응답 유실·이미 소비됨은 다음 재조회에서 판정해요.
            job = self.db.query(GooglePurchaseModel).filter_by(transaction_id=key).populate_existing().with_for_update().one_or_none()
            if job and job.status == 'pending':
                job.attempts += 1
                job.updated_at = datetime.utcnow()
                job.next_attempt_at = job.updated_at + timedelta(seconds=min(3600, 30 * 2 ** min(job.attempts, 7)))
            self.db.commit()
            return False
        self._close_job(key, 'consumed')
        self.db.commit()
        return True

    def _close_job(self, key, status):
        job = self.db.query(GooglePurchaseModel).filter_by(transaction_id=key).populate_existing().with_for_update().one_or_none()
        if job:
            # 늦은 소비 성공이 환불 상태를 되돌리지 않아요.
            if job.status != 'revoked':
                job.status = status
            job.encrypted_token = None
            job.updated_at = datetime.utcnow()
            if job.user_id is None:
                self.db.delete(job)

    def _revoke(self, profile, record):
        record.status = 'revoked'
        lot = self.db.query(CreditLotModel).filter_by(user_id=profile.id, source='google', source_key=record.transaction_id).one_or_none()
        if lot:
            CreditLedger(self.db).revoke_lot(profile, lot)

    def refund(self, token: str) -> None:
        """Google의 인증된 Voided Purchases 조회 결과에만 사용해요."""
        key = transaction_key(token)
        try:
            record = self.db.get(PurchaseDeliveryModel, key)
            owner = record.user_id if record else None
            if owner is None:
                tx = self.gateway.lookup(token)
                mapping = self.db.get(GoogleAccountModel, tx.account)
                owner = mapping.user_id if mapping else None
            if owner:
                try:
                    profile = CreditLedger(self.db).lock(owner)
                except NoResultFound:
                    profile = None
                record = self.db.query(PurchaseDeliveryModel).filter_by(transaction_id=key).populate_existing().one_or_none()
                if profile and record:
                    self._revoke(profile, record)
            remember(self.db, 'transaction', key, 'revoked')
            self._close_job(key, 'revoked')
            self.db.commit()
        except Exception:
            self.db.rollback()
            raise
