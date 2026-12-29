from datetime import date, datetime, timedelta
from uuid import uuid4

from sqlalchemy import create_engine
from sqlalchemy.orm import Session

from database import Base
from domains.admin.analytics import dashboard
from domains.admin.service import AdminEntitlementService
from domains.auth.models import ProfileModel
from domains.conversation.enums import MessageRole
from domains.conversation.models import ConversationModel, GuestTurnUsageModel, MessageModel
from shared.billing_models import CreditLotModel, PurchaseDeliveryModel
from shared.credit_ledger import CreditLedger


def test_user_detail_counts_committed_turns_and_existing_active_chats():
    engine = create_engine("sqlite://")
    Base.metadata.create_all(engine)
    with Session(engine) as db:
        member = ProfileModel(id=str(uuid4()), name="Member")
        guest = ProfileModel(id=str(uuid4()), name="Guest", is_guest=True)
        db.add_all([member, guest])
        db.flush()
        chat = ConversationModel(id=str(uuid4()), user_id=member.id)
        db.add(chat)
        for active in (True, False):
            db.add(ConversationModel(id=str(uuid4()), user_id=guest.id, slot_active=active))
        db.add(GuestTurnUsageModel(id=str(uuid4()), user_id=guest.id, request_key="guest",
                                   status="committed", committed_at=datetime.utcnow()))
        ledger = CreditLedger(db)
        for key in ("done", "pending", "failed"):
            ledger.reserve(member, key)
        ledger.commit(member.id, "done")
        ledger.release(member.id, "failed")
        service = AdminEntitlementService(db)
        detail = service.user_detail(member)
        assert (detail["used_turns"], detail["used_conversations"]) == (1, 1)
        db.delete(chat)
        db.flush()
        detail = service.user_detail(member)
        assert (detail["used_turns"], detail["used_conversations"]) == (1, 0)
        detail = service.user_detail(guest)
        assert (detail["used_turns"], detail["used_conversations"]) == (1, 1)

        guest.created_at = member.created_at + timedelta(days=1)
        unused = ProfileModel(id=str(uuid4()), name="신규", created_at=guest.created_at + timedelta(days=1))
        db.add(unused)
        options = dict(q=None, is_admin=False, sort="usage", limit=3, offset=0)
        for summary in (True, False):
            rows = service.list_users(**options, summary=summary)["results"]
            assert [(row["id"], row["used_turns"]) for row in rows] == [
                (guest.id, 1), (member.id, 1), (unused.id, 0),
            ]
        ledger.commit(member.id, "pending")
        first = service.list_users(**dict(options, limit=1), summary=True)["results"]
        assert [(row["id"], row["used_turns"]) for row in first] == [(member.id, 2)]


def test_signup_cohort_and_matching_user_lists():
    engine = create_engine("sqlite://")
    Base.metadata.create_all(engine)
    joined = datetime(2026, 1, 1, 15)  # 한국시간 1월 2일 자정
    week = timedelta(days=7)
    tick = timedelta(microseconds=1)
    start, end = date(2026, 1, 2), date(2026, 1, 4)

    with Session(engine) as db:
        def member(at=joined, **flags):
            profile = ProfileModel(id=str(uuid4()), name="Learner", created_at=at, **flags)
            db.add(profile)
            db.flush()
            return profile.id

        def purchase(user, at, environment='Production', provider='apple', status='granted'):
            tx = str(uuid4())
            db.add(PurchaseDeliveryModel(transaction_id=tx, user_id=user, provider=provider,
                product_id='turns', environment=environment, resource_kind='turns',
                quantity=5, status=status, created_at=at))
            db.add(CreditLotModel(user_id=user, source=provider, source_key=tx, quantity=5))

        def message(user, at, role):
            chat = ConversationModel(id=str(uuid4()), user_id=user)
            db.add(chat)
            db.flush()
            db.add(MessageModel(id=str(uuid4()), conversation_id=chat.id, created_at=at,
                                role=role, content='test'))

        member(joined - tick)
        buyer = member()
        later = member(joined + tick)
        message(member(is_guest=True), joined + tick, MessageRole.USER)
        message(member(is_admin=True), joined + tick, MessageRole.USER)
        recent = member(joined + timedelta(days=2))
        purchase(buyer, joined + week - tick, provider='google')
        purchase(buyer, joined)
        purchase(later, joined + week + tick)
        purchase(recent, joined + timedelta(days=2), environment='Sandbox')
        purchase(recent, joined + timedelta(days=2), status='revoked')
        message(buyer, joined, MessageRole.USER)
        message(buyer, joined + tick, MessageRole.USER)
        message(later, joined, MessageRole.USER)
        message(later, joined + tick, MessageRole.ASSISTANT)
        message(later, joined + week + tick, MessageRole.USER)
        message(recent, joined + week + 2*tick, MessageRole.USER)
        message(recent, joined + week, MessageRole.ASSISTANT)
        db.commit()

        metrics = dashboard(db, start, end, joined + week + tick)
        assert metrics['total_members'] == 4 and metrics['active_chat_members_7d'] == 2
        other_period = dashboard(db, start - week, end - week, joined + week + tick)
        assert other_period['signups'] == 0
        assert other_period['total_members'] == 4 and other_period['active_chat_members_7d'] == 2
        assert metrics['new_members_7d'] == other_period['new_members_7d'] == 2
        assert dashboard(db, start, start, joined)['new_members_7d'] == 2
        assert metrics['signups'] == 3 and metrics['previous'] == 1
        assert [row['count'] for row in metrics['daily']] == [2, 0, 1]
        assert (metrics['eligible'], metrics['conversation'], metrics['purchase']) == (2, 1, 1)
        assert dashboard(db, start, end, joined + week - tick)['eligible'] == 0

        service = AdminEntitlementService(db)
        options = dict(q=None, is_admin=False, is_guest=False, start=start, end=end, limit=10, offset=0)
        for metric in ('purchase', 'conversation'):
            rows = service.list_users(**options, metric=metric)['results']
            expected = {buyer, recent} if metric == 'conversation' else {buyer}
            assert {user['id'] for user in rows} == expected
        rows = service.list_users(**options, has_purchase=True, sort='oldest')['results']
        assert [user['id'] for user in rows] == [buyer, later]
        assert all(user['has_purchase'] for user in rows)
        assert service.list_users(**options, has_purchase=False)['results'][0]['id'] == recent
        assert service.user_detail(service.user(buyer))['purchase_count'] == 2
        assert service.user_detail(service.user(recent))['purchase_count'] == 0
        assert service.user_detail(service.user(buyer))['last_user_message_at'] == joined + tick
        assert service.user_detail(service.user(recent))['last_user_message_at'] == joined + week + 2*tick
        message(recent, joined + week + 3*tick, MessageRole.ASSISTANT)
        assert service.user_detail(service.user(recent))['last_user_message_at'] == joined + week + 2*tick
        assert service.user_detail(service.user(member()))['last_user_message_at'] is None
        history = service.purchases(service.user(buyer), limit=1, offset=0)
        assert history['total_count'] == 2
        assert history['results'][0]['provider'] == 'google'
        assert history['results'][0]['support_refund_eligible']


def test_summary_page_uses_only_two_reads():
    from sqlalchemy import event

    engine = create_engine("sqlite://")
    Base.metadata.create_all(engine)
    with Session(engine) as db:
        db.add_all(ProfileModel(id=str(uuid4()), name="회원") for _ in range(25))
        db.commit()
        statements = []

        @event.listens_for(engine, "before_cursor_execute")
        def record(connection, cursor, statement, parameters, context, executemany):
            statements.append(statement.split()[0].upper())

        page = AdminEntitlementService(db).list_users(q=None, is_admin=False, is_guest=False,
            has_purchase=False, offset=0, limit=20, summary=True)
        assert page["total_count"] == 25 and len(page["results"]) == 20
        assert statements == ["SELECT", "SELECT"]
