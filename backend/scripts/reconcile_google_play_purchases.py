"""미완료 소비와 누락된 환불을 복구해요. 실제 Google API를 호출해요."""
from datetime import datetime, timedelta, timezone

from config import get_settings
from database import SessionLocal
from domains.auth import models  # noqa: F401
from domains.conversation import models as conversation_models  # noqa: F401
from domains.grammar import models as grammar_models  # noqa: F401
from domains.billing.google_play import GooglePlayGateway
from domains.billing.google_service import GoogleBillingService, decrypt_job
from shared.billing_models import GooglePurchaseModel, BillingCursorModel


def reconcile(db, gateway, now=None):
    now = now or datetime.now(timezone.utc).replace(tzinfo=None)
    service = GoogleBillingService(db, gateway)
    jobs = db.query(GooglePurchaseModel).filter(
        GooglePurchaseModel.status == 'pending', GooglePurchaseModel.next_attempt_at <= now).all()
    errors = 0
    for job in jobs:
        job_key = job.transaction_id
        try:
            service.verify(decrypt_job(job))
        except Exception:
            db.rollback()
            retry = db.query(GooglePurchaseModel).filter_by(transaction_id=job_key).with_for_update().one_or_none()
            if retry and retry.status == 'pending':
                retry.attempts += 1
                retry.updated_at = now
                retry.next_attempt_at = now + timedelta(seconds=min(3600, 30 * 2 ** min(retry.attempts, 7)))
            db.commit()
            errors += 1
    cursor = db.get(BillingCursorModel, 'google-voided')
    start = max(now - timedelta(days=30), (cursor.completed_at - timedelta(hours=1)) if cursor else now - timedelta(days=30))
    # 한 페이지라도 실패하면 cursor를 전진시키지 않아요.
    for purchase in gateway.voided(int(start.replace(tzinfo=timezone.utc).timestamp() * 1000),
                                  int(now.replace(tzinfo=timezone.utc).timestamp() * 1000)):
        service.refund(purchase['purchaseToken'])
    # 중복 worker가 이전 완료 시각으로 되돌리지 않도록 잠금·최댓값을 사용해요.
    from sqlalchemy.dialects.postgresql import insert as pg_insert
    from sqlalchemy.dialects.sqlite import insert as sqlite_insert
    insert = pg_insert if db.get_bind().dialect.name == 'postgresql' else sqlite_insert
    db.execute(insert(BillingCursorModel).values(name='google-voided', completed_at=now).on_conflict_do_nothing())
    cursor = db.query(BillingCursorModel).filter_by(name='google-voided').populate_existing().with_for_update().one()
    cursor.completed_at = max(cursor.completed_at, now)
    db.commit()
    return errors


def main():
    with SessionLocal() as db:
        errors = reconcile(db, GooglePlayGateway(get_settings()))
    print(f'Google Play reconciliation: pending_failures={errors}')
    if errors:
        raise SystemExit(1)


if __name__ == '__main__':
    main()
