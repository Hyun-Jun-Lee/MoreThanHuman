"""현재 남아 있는 프로필·메시지·지급 기록 기준 관리자 통계."""
from datetime import date, datetime, time, timedelta

from sqlalchemy import String, case, cast, func, select
from sqlalchemy.orm import Session

from domains.auth.models import ProfileModel
from domains.conversation.enums import MessageRole
from domains.conversation.models import ConversationModel, MessageModel
from shared.billing_models import PurchaseDeliveryModel

KST_OFFSET = timedelta(hours=9)
WEEK = timedelta(days=7)


def date_bounds(start: date | None, end: date | None):
    if start and end and start > end:
        raise ValueError("시작일은 종료일 이전이어야 해요.")
    try:
        return (datetime.combine(start, time.min) - KST_OFFSET if start else None,
                datetime.combine(end, time.min) + timedelta(days=1) - KST_OFFSET if end else None)
    except OverflowError as exc:
        raise ValueError("조회 가능한 날짜를 입력해 주세요.") from exc


def paid_purchase(user_id=ProfileModel.id):
    return select(PurchaseDeliveryModel.transaction_id).where(
        PurchaseDeliveryModel.user_id == user_id,
        PurchaseDeliveryModel.environment == 'Production',
        PurchaseDeliveryModel.status == 'granted',
    )


def last_user_message_at(db: Session, user_id: str) -> datetime | None:
    return db.scalar(select(func.max(MessageModel.created_at)).join(
        ConversationModel, MessageModel.conversation_id == ConversationModel.id,
    ).where(ConversationModel.user_id == user_id, MessageModel.role == MessageRole.USER))


def within_week(db, event_time):
    joined = ProfileModel.created_at
    if db.get_bind().dialect.name == 'sqlite':
        # SQLite 날짜 함수는 소수 초를 반올림하므로 원래 초 이하 부분을 보존해요.
        deadline = cast(func.datetime(func.substr(joined, 1, 19), '+7 days'), String) + func.substr(joined, 20)
    else:
        deadline = joined + WEEK
    return (event_time >= joined) & (event_time < deadline)


def conversion(db, metric):
    if metric == 'purchase':
        return paid_purchase().where(within_week(db, PurchaseDeliveryModel.created_at)).exists()
    return select(MessageModel.id).join(
        ConversationModel, MessageModel.conversation_id == ConversationModel.id
    ).where(ConversationModel.user_id == ProfileModel.id, MessageModel.role == MessageRole.USER,
            within_week(db, MessageModel.created_at)).exists()


def dashboard(db: Session, start: date | None, end: date | None, now: datetime):
    today = (now + KST_OFFSET).date()
    end = end or today
    if end > today:
        raise ValueError("종료일은 오늘까지 선택할 수 있어요.")
    try:
        start = start or end - timedelta(days=29)
        lower, upper = date_bounds(start, end)
        span = upper - lower
        previous_lower = lower - span
    except OverflowError as exc:
        raise ValueError("조회 가능한 날짜를 입력해 주세요.") from exc
    joined = ProfileModel.created_at
    members = db.query(ProfileModel).filter_by(is_admin=False, is_guest=False)
    total_members, new_members = members.with_entities(
        func.count(ProfileModel.id),
        func.count(case((joined.between(now - WEEK, now), 1))),
    ).one()
    active_chat_members = members.join(ConversationModel, ConversationModel.user_id == ProfileModel.id).join(
        MessageModel, MessageModel.conversation_id == ConversationModel.id
    ).filter(MessageModel.role == MessageRole.USER, MessageModel.created_at >= now - WEEK,
             MessageModel.created_at <= now).with_entities(func.count(func.distinct(ProfileModel.id))).scalar()
    previous = members.filter(joined >= previous_lower, joined < lower).count()
    cohort = members.filter(joined >= lower, joined < upper)
    mature = joined <= now - WEEK
    if db.get_bind().dialect.name == 'sqlite':
        local_day = func.date(func.substr(joined, 1, 19), '+9 hours')
    else:
        local_day = func.date(joined + KST_OFFSET)
    counts = {str(day): count for day, count in cohort.with_entities(
        local_day, func.count()).group_by(local_day).all()}
    eligible, chats, purchases = cohort.filter(mature).with_entities(
        func.count(ProfileModel.id),
        func.count(case((conversion(db, 'conversation'), 1))),
        func.count(case((conversion(db, 'purchase'), 1))),
    ).one()
    days = ((start + timedelta(days=i)).isoformat() for i in range(span.days))
    daily = [{'date': day, 'count': counts.get(day, 0)} for day in days]
    return dict(start=start, end=end, signups=sum(counts.values()), previous=previous,
                total_members=total_members, new_members_7d=new_members, active_chat_members_7d=active_chat_members,
                eligible=eligible, conversation=chats, purchase=purchases, daily=daily)
