from dataclasses import replace
from datetime import datetime
from uuid import uuid4

import pytest
from sqlalchemy import create_engine
from sqlalchemy.orm import Session

from database import Base
from domains.auth.models import ProfileModel
from domains.conversation import models  # noqa: F401
from domains.grammar import models as grammar_models  # noqa: F401
from domains.billing.google_play import PlayPurchase, PlayUnavailable, decode_purchase
from domains.billing.google_service import GoogleBillingService
from domains.billing.service import PurchaseOwnedByAnotherAccount
from shared.billing_models import PurchaseDeliveryModel, GooglePurchaseModel, CreditLotModel
from domains.billing.google_service import transaction_key
from shared.credit_ledger import CreditLedger


class Gateway:
    def __init__(self):
        self.purchase = PlayPurchase('com.morethanhuman.curitalk.turns.5', '', 'PURCHASED', False, False)
        self.fail_consume = False
        self.consumes = 0

    def lookup(self, token):
        return self.purchase

    def consume(self, token, product):
        if self.fail_consume:
            raise PlayUnavailable('offline')
        self.consumes += 1
        self.purchase = replace(self.purchase, consumed=True)


@pytest.fixture
def setup():
    engine = create_engine('sqlite://')
    Base.metadata.create_all(engine)
    with Session(engine) as db:
        user = ProfileModel(id=str(uuid4()), name='Member')
        db.add(user)
        db.commit()
        gateway = Gateway()
        service = GoogleBillingService(db, gateway)
        gateway.purchase = replace(gateway.purchase, account=service.account_id(user.id))
        yield db, user, gateway, service
    engine.dispose()


def test_deliver_once_and_retry_consumption_after_restart(setup):
    db, user, gateway, service = setup
    gateway.fail_consume = True
    first = service.verify('token', user.id)
    assert first['delivery_status'] == 'granted'
    assert first['consumed'] is False
    assert CreditLedger(db).balance(user)['paid_turns'] == 5
    db.commit()
    gateway.fail_consume = False
    result = GoogleBillingService(db, gateway).verify('token', user.id)
    assert result['consumed'] is True
    assert db.query(PurchaseDeliveryModel).count() == 1
    assert CreditLedger(db).balance(user)['paid_turns'] == 5


def test_other_account_never_receives_or_consumes_purchase(setup):
    db, user, gateway, service = setup
    other = ProfileModel(id=str(uuid4()), name='Other')
    db.add(other)
    db.commit()
    with pytest.raises(PurchaseOwnedByAnotherAccount):
        service.verify('token', other.id)
    assert gateway.consumes == 0
    assert db.query(PurchaseDeliveryModel).count() == 0


@pytest.mark.parametrize('state', ['PENDING', 'CANCELLED'])
def test_non_purchased_never_grants(setup, state):
    db, user, gateway, service = setup
    gateway.purchase = replace(gateway.purchase, state=state)
    service.verify('token', user.id)
    assert gateway.consumes == 0
    assert db.query(PurchaseDeliveryModel).filter_by(status='granted').count() == 0


def test_refund_before_delivery_blocks_late_purchase(setup):
    db, user, gateway, service = setup
    service.refund('token')
    assert service.verify('token', user.id)['delivery_status'] == 'revoked'
    assert CreditLedger(db).balance(user)['paid_turns'] == 0


def test_refund_revokes_only_that_purchase(setup):
    db, user, gateway, service = setup
    service.verify('one', user.id)
    gateway.purchase = replace(gateway.purchase, consumed=False)
    service.verify('two', user.id)
    service.refund('one')
    service.refund('one')
    assert CreditLedger(db).balance(user)['paid_turns'] == 5


def test_server_notification_can_deliver_without_app_verify(setup):
    db, user, gateway, service = setup
    assert service.verify('token')['delivery_status'] == 'granted'
    assert service.verify('token', user.id)['consumed'] is True
    assert db.query(PurchaseDeliveryModel).count() == 1


def test_saved_token_is_not_plaintext(setup):
    db, user, gateway, service = setup
    gateway.fail_consume = True
    service.verify('secret-token', user.id)
    row = db.query(GooglePurchaseModel).one()
    assert 'secret-token' not in row.encrypted_token


def test_deleted_account_cannot_regrant_and_pending_consume_is_retained(setup):
    from domains.auth.deletion import AccountDeletionService
    from shared.billing_models import GoogleAccountModel
    from shared.billing_tombstones import remember
    db, user, gateway, service = setup
    gateway.fail_consume = True
    service.verify('token', user.id)
    # 실제 삭제가 사용하는 가명 경계를 먼저 확인해요.
    remember(db, 'google_account', gateway.purchase.account, 'deleted')
    db.query(GoogleAccountModel).filter_by(user_id=user.id).delete()
    db.query(GooglePurchaseModel).update({'user_id': None})
    db.query(PurchaseDeliveryModel).delete()
    db.commit()
    gateway.fail_consume = False
    assert service.verify('token', str(uuid4()))['delivery_status'] == 'deleted'
    assert db.query(PurchaseDeliveryModel).count() == 0
    assert gateway.consumes == 1


def test_reconcile_keeps_cursor_when_refund_page_fails(setup):
    from scripts.reconcile_google_play_purchases import reconcile
    from shared.billing_models import BillingCursorModel
    db, user, gateway, service = setup
    def failed_pages(*_):
        yield {'purchaseToken': 'refund'}
        raise PlayUnavailable('next page offline')
    gateway.voided = failed_pages
    with pytest.raises(PlayUnavailable):
        reconcile(db, gateway)
    assert db.get(BillingCursorModel, 'google-voided') is None
    assert service.verify('refund', user.id)['delivery_status'] == 'revoked'


def test_decode_rejects_multiple_quantity_and_unknown_product():
    payload = {'purchaseStateContext': {'purchaseState': 'PURCHASED'},
               'obfuscatedExternalAccountId': 'account',
               'productLineItem': [{'productId': 'unknown', 'productOfferDetails': {'quantity': 1}}]}
    with pytest.raises(ValueError):
        decode_purchase(payload)
    payload['productLineItem'][0]['productId'] = 'com.morethanhuman.curitalk.turns.5'
    payload['productLineItem'][0]['productOfferDetails']['quantity'] = 2
    with pytest.raises(ValueError):
        decode_purchase(payload)


@pytest.mark.asyncio
async def test_real_account_deletion_detaches_pending_token_and_never_regrants(setup, monkeypatch):
    import httpx
    from types import SimpleNamespace
    from domains.auth.deletion import AccountDeletionService
    from shared.billing_models import GoogleAccountModel
    db, user, gateway, service = setup
    owner = user.id
    gateway.fail_consume = True
    service.verify('pending-token', owner)
    monkeypatch.setattr('domains.auth.deletion.cache_files', lambda: None)
    monkeypatch.setattr('domains.auth.deletion.get_settings', lambda: SimpleNamespace(
        supabase_secret_key='server-only', supabase_auth_url='https://supabase.test/auth/v1',
        supabase_auth_timeout_seconds=1.0))
    async with httpx.AsyncClient(transport=httpx.MockTransport(lambda _: httpx.Response(204))) as client:
        deletion = AccountDeletionService(db, client)
        deletion.start(owner)
        await deletion.process(owner)
    assert db.query(GoogleAccountModel).count() == 0
    assert db.query(PurchaseDeliveryModel).count() == 0
    assert db.query(GooglePurchaseModel).one().user_id is None
    gateway.fail_consume = False
    result = service.verify('pending-token')
    assert result == {'delivery_status': 'deleted', 'terminal': True, 'consumed': True}
    assert db.query(GooglePurchaseModel).count() == 0
    assert db.query(PurchaseDeliveryModel).count() == 0


def test_consumption_response_loss_is_recovered_without_granting_again(setup):
    db, user, gateway, service = setup
    original = gateway.consume
    def lost(token, product):
        original(token, product)
        raise PlayUnavailable('response lost')
    gateway.consume = lost
    assert service.verify('token', user.id)['consumed'] is False
    assert service.verify('token', user.id)['consumed'] is True
    assert CreditLedger(db).balance(user)['paid_turns'] == 5
    assert db.query(GooglePurchaseModel).one().encrypted_token is None


def test_invalid_notification_shape_does_not_become_server_error(setup, monkeypatch):
    import base64
    from fastapi import HTTPException
    from domains.billing.google_router import notification, PushRequest
    monkeypatch.setattr('domains.billing.google_router.verify_push_authorization', lambda *_: None)
    _, _, _, service = setup
    with pytest.raises(HTTPException) as error:
        notification(PushRequest(message={'messageId': 'bad', 'data': base64.b64encode(b'[]').decode()}), 'Bearer test', service)
    assert error.value.status_code == 400


def test_deletion_started_blocks_rtdn_before_profile_purge(setup):
    from domains.auth.models import AccountDeletionModel
    db, user, gateway, service = setup
    db.add(AccountDeletionModel(user_id=user.id, receipt_hash='receipt', status='processing'))
    db.commit()
    with pytest.raises(PurchaseOwnedByAnotherAccount):
        service.verify('token')
    assert gateway.consumes == 0
    assert db.query(PurchaseDeliveryModel).count() == 0


@pytest.mark.parametrize('slots', [1, 3])
def test_slot_bundle_is_delivered_once_and_repeat_purchase_grants_again(setup, slots):
    db, user, gateway, service = setup
    gateway.purchase = replace(gateway.purchase, product=f'com.morethanhuman.curitalk.slots.plus.{slots}')
    gateway.fail_consume = True
    first = service.verify('slot-one', user.id)
    assert first['additional_slots'] == slots
    assert first['paid_turns'] == slots * 10
    gateway.fail_consume = False
    assert service.verify('slot-one')['paid_turns'] == slots * 10
    gateway.purchase = replace(gateway.purchase, consumed=False)
    second = service.verify('slot-two', user.id)
    assert second['additional_slots'] == slots * 2
    assert second['paid_turns'] == slots * 20
    assert db.query(CreditLotModel).filter_by(source='google').count() == 2


@pytest.mark.parametrize('slots', [1, 3])
def test_slot_refund_revokes_slots_and_unused_bundle_only(setup, slots):
    db, user, gateway, service = setup
    gateway.purchase = replace(gateway.purchase, product=f'com.morethanhuman.curitalk.slots.plus.{slots}')
    service.verify('slot', user.id)
    ledger = CreditLedger(db)
    ledger.ensure_trial(user).revoked_at = datetime.utcnow()
    ledger.reserve(user, 'used-bundle-credit')
    ledger.commit(user.id, 'used-bundle-credit')
    gateway.purchase = replace(gateway.purchase, product='com.morethanhuman.curitalk.turns.5', consumed=False)
    service.verify('unrelated', user.id)
    service.refund('slot')
    service.refund('slot')
    balance = ledger.balance(user)
    assert balance['additional_slots'] == 0
    assert balance['paid_turns'] == 5
    lot = db.query(CreditLotModel).filter_by(source_key=transaction_key('slot')).one()
    assert lot.revoked_at is not None
    assert lot.quantity == slots * 10


@pytest.mark.parametrize('slots', [1, 3])
def test_refund_before_slot_delivery_never_grants_bundle(setup, slots):
    db, user, gateway, service = setup
    gateway.purchase = replace(gateway.purchase, product=f'com.morethanhuman.curitalk.slots.plus.{slots}')
    service.refund('slot')
    result = service.verify('slot', user.id)
    assert result['additional_slots'] == 0
    assert result['paid_turns'] == 0
    assert db.query(CreditLotModel).filter_by(source='google').count() == 0


def test_existing_slot_purchase_does_not_gain_retroactive_bundle(setup):
    db, user, gateway, service = setup
    gateway.purchase = replace(gateway.purchase, product='com.morethanhuman.curitalk.slots.plus.1')
    db.add(PurchaseDeliveryModel(transaction_id=transaction_key('old-slot'), provider='google', user_id=user.id,
        product_id=gateway.purchase.product, environment='Production', resource_kind='slots', quantity=1, status='granted'))
    db.commit()
    result = service.verify('old-slot', user.id)
    assert result['additional_slots'] == 1
    assert result['paid_turns'] == 0


def test_slot_and_bundle_rollback_together_on_grant_failure(setup, monkeypatch):
    db, user, gateway, service = setup
    gateway.purchase = replace(gateway.purchase, product='com.morethanhuman.curitalk.slots.plus.1')
    original = CreditLedger.grant_turns
    def fail_after_grant(ledger, *args, **kwargs):
        original(ledger, *args, **kwargs)
        raise RuntimeError('grant failed')
    with monkeypatch.context() as patch:
        patch.setattr(CreditLedger, 'grant_turns', fail_after_grant)
        with pytest.raises(RuntimeError, match='grant failed'):
            service.verify('slot', user.id)
    assert db.query(PurchaseDeliveryModel).count() == 0
    assert db.query(CreditLotModel).count() == 0
    assert gateway.consumes == 0
    assert service.verify('slot', user.id)['paid_turns'] == 10
