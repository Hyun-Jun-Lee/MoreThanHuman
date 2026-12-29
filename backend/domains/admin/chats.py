"""담당자가 선택한 계정의 채팅을 읽고 본문 열람을 기록해요."""
from sqlalchemy import func
from sqlalchemy.orm import Session

from domains.admin.models import AdminChatReadModel
from domains.conversation.enums import MessageRole
from domains.conversation.models import ConversationModel as Chat, MessageModel as Message


VISIBLE_ROLES = (MessageRole.USER, MessageRole.ASSISTANT)


def list_chats(db: Session, user_id: str, offset: int, limit: int) -> dict:
    last = func.max(Message.created_at)
    rows = db.query(Chat.id, Chat.title, last.label("last_message_at")).outerjoin(
        Message, (Message.conversation_id == Chat.id) & Message.role.in_(VISIBLE_ROLES),
    ).filter(Chat.user_id == user_id).group_by(Chat.id, Chat.title, Chat.created_at).order_by(
        func.coalesce(last, Chat.created_at).desc(), Chat.id,
    ).offset(offset).limit(limit + 1).all()
    return {"results": [dict(row._mapping) for row in rows[:limit]], "has_more": len(rows) > limit}


def read_chat(db: Session, user_id: str, chat_id: str, reader: str, offset: int, limit: int):
    if not db.query(Chat.id).filter_by(user_id=user_id, id=chat_id).first():
        return None
    messages = db.query(Message.role, Message.content, Message.created_at).join(
        Chat, Chat.id == Message.conversation_id,
    ).filter(Chat.id == chat_id, Chat.user_id == user_id)
    has_user_message = db.query(messages.filter(Message.role == MessageRole.USER).exists()).scalar()
    rows = messages.filter(Message.role.in_(VISIBLE_ROLES)).order_by(
        Message.created_at, Message.id,
    ).offset(offset).limit(limit + 1).all()
    db.add(AdminChatReadModel(reader=reader, user_id=user_id, conversation_id=chat_id))
    db.commit()
    return {"results": [dict(row._mapping) for row in rows[:limit]], "has_more": len(rows) > limit,
            "has_user_message": has_user_message}
