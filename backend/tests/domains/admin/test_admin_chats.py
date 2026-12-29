from datetime import datetime, timedelta
from types import SimpleNamespace
from uuid import uuid4

from fastapi import FastAPI
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import Session
from sqlalchemy.pool import StaticPool

from database import Base, get_db
from domains.admin.models import AdminAccessSessionModel, AdminChatReadModel
from domains.admin.router import access_router, router
from domains.auth.models import ProfileModel
from domains.conversation.enums import MessageRole
from domains.conversation.models import ConversationModel, MessageModel


def test_chat_reader_scope_order_pagination_and_audit(monkeypatch):
    settings = SimpleNamespace(admin_access_code="test-code", is_dev=True)
    monkeypatch.setattr("domains.admin.access.get_settings", lambda: settings)
    engine = create_engine("sqlite://", connect_args={"check_same_thread": False}, poolclass=StaticPool)
    Base.metadata.create_all(engine)
    with Session(engine) as db:
        owner, other, chat, ai_only = (str(uuid4()) for _ in range(4))
        for uid in (owner, other):
            db.add(ProfileModel(id=uid, name="회원"))
        now = datetime.utcnow()
        for cid in (chat, ai_only):
            db.add(ConversationModel(id=cid, user_id=owner, title="대화"))
        for index, (cid, role) in enumerate(((ai_only, MessageRole.ASSISTANT), (chat, MessageRole.USER),
                                             (chat, MessageRole.ASSISTANT), (chat, MessageRole.SYSTEM))):
            db.add(MessageModel(id=str(uuid4()), conversation_id=cid, role=role, content=str(index),
                                created_at=now + timedelta(seconds=index)))
        db.commit()
        app = FastAPI()
        app.include_router(access_router)
        app.include_router(router)
        app.dependency_overrides[get_db] = lambda: db
        client = TestClient(app)
        path = f"/api/admin/users/{owner}/chats/"
        assert client.get(path).status_code == client.get(path + chat + "/").status_code == 401
        assert client.post("/api/admin/access/verify/", json={"code": "test-code"}).status_code == 200
        def get(url):
            return client.get(url).json()["data"]
        page = get(path + "?limit=1")
        assert page["has_more"] and [r["id"] for r in page["results"]] == [chat]
        assert "content" not in page["results"][0]
        assert get(f"/api/admin/users/{other}/chats/")["results"] == []
        assert client.get(f"/api/admin/users/{other}/chats/{chat}/").status_code == 404
        assert db.query(AdminChatReadModel).count() == 0
        page = get(path + chat + "/?limit=1")
        assert page["has_user_message"] and page["has_more"] and page["results"][0]["role"] == "user"
        page = get(path + chat + "/?offset=1")
        assert not page["has_more"] and [r["content"] for r in page["results"]] == ["2"]
        assert not get(path + ai_only + "/")["has_user_message"]
        session = db.query(AdminAccessSessionModel).one()
        log = db.query(AdminChatReadModel).filter_by(reader=f"session:{session.token_hash}",
                                                    user_id=owner, conversation_id=chat)
        assert log.count() == 2 and log.first().viewed_at is not None
        settings.admin_access_code = "rotated-code"
        assert client.get(path).status_code == client.get(path + chat + "/").status_code == 401
