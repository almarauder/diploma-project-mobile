from datetime import datetime, timedelta, timezone

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import delete, func, or_, select
from sqlalchemy.orm import Session

from app import models, schemas
from app.agent import apply_action, run_agent
from app.config import settings
from app.database import get_db
from app.security import animals_filter, current_user

router = APIRouter(prefix="/chat", tags=["chat"])

HISTORY_MESSAGES = 12      # сколько последних сообщений диалога передаём модели
ACTION_TTL_MIN = 30        # сколько живёт предложенное действие


def _conversation(db: Session, user: models.User, conv_id: int) -> models.ChatConversation:
    C = models.ChatConversation
    conv = db.scalar(select(C).where(C.id == conv_id, C.user_id == user.id))
    if conv is None:
        raise HTTPException(404, "Диалог не найден")
    return conv


@router.get("/suggestions")
def chat_suggestions(user: models.User = Depends(current_user), db: Session = Depends(get_db)):
    """Персональные карточки-подсказки для стартового экрана ИИ-агента."""
    animal = db.scalar(
        select(models.Animal)
        .where(animals_filter(user), models.Animal.status == "ACTIVE", models.Animal.name.is_not(None))
        .order_by(models.Animal.id.asc())
        .limit(1)
    )
    first_card = (
        {"title": f"{animal.name} стал меньше есть", "subtitle": "Что проверить в первую очередь?"}
        if animal else
        {"title": "Снижение аппетита у животного", "subtitle": "Что проверить до приезда врача?"}
    )
    return [
        first_card,
        {"title": "Кормление КРС осенью", "subtitle": "Как плавно перейти на зимний рацион?"},
        {"title": "Чек-лист обхода стада", "subtitle": "На что обратить внимание утром?"},
    ]


@router.post("/messages", response_model=schemas.ChatOut)
def send_message(data: schemas.ChatIn, user: models.User = Depends(current_user),
                 db: Session = Depends(get_db)):
    M, C = models.ChatMessage, models.ChatConversation
    now = datetime.now(timezone.utc)

    if not user.consent_at:
        raise HTTPException(403, "consent_required")      # данные уходят внешней ИИ-модели

    def _count(hours: int) -> int:
        return db.scalar(select(func.count()).select_from(M).join(C, C.id == M.conversation_id)
                         .where(C.user_id == user.id, M.role == "user",
                                M.created_at > now - timedelta(hours=hours)))

    if _count(1) >= settings.CHAT_LIMIT_PER_HOUR or _count(24) >= settings.CHAT_LIMIT_PER_DAY:
        raise HTTPException(429, "Слишком много сообщений, попробуйте позже")

    if data.conversation_id:
        conv = _conversation(db, user, data.conversation_id)
    else:
        conv = C(user_id=user.id, title=data.text[:60])
        db.add(conv)
        db.commit()
        db.refresh(conv)

    rows = db.scalars(select(M).where(M.conversation_id == conv.id)
                      .order_by(M.id.desc()).limit(HISTORY_MESSAGES)).all()
    history = [{"role": m.role, "content": m.content} for m in reversed(rows)]

    db.add(M(conversation_id=conv.id, role="user", content=data.text))
    conv.updated_at = now
    db.commit()

    reply, pending = run_agent(db, user, conv.id, history, data.text)

    db.add(M(conversation_id=conv.id, role="assistant", content=reply))
    conv.updated_at = datetime.now(timezone.utc)
    db.commit()
    return schemas.ChatOut(
        conversation_id=conv.id, reply=reply,
        pending_actions=[schemas.PendingOut.model_validate(p) for p in pending])


@router.get("/conversations", response_model=list[schemas.ConversationOut])
def conversations(
    search: str | None = None,
    archived: bool = False,
    user: models.User = Depends(current_user),
    db: Session = Depends(get_db),
):
    C, M = models.ChatConversation, models.ChatMessage
    q = select(C).where(C.user_id == user.id, C.is_archived.is_(archived))
    if search and search.strip():
        s = f"%{search.strip()}%"
        msg_match = select(M.conversation_id).where(M.content.ilike(s))
        q = q.where(or_(C.title.ilike(s), C.id.in_(msg_match)))
    return db.scalars(q.order_by(C.updated_at.desc()).limit(50)).all()


@router.patch("/conversations/{conv_id}", response_model=schemas.ConversationOut)
def update_conversation(
    conv_id: int,
    data: schemas.ConversationUpdate,
    user: models.User = Depends(current_user),
    db: Session = Depends(get_db),
):
    conv = _conversation(db, user, conv_id)
    updates = data.model_dump(exclude_unset=True)
    for k, v in updates.items():
        setattr(conv, k, v.strip() if isinstance(v, str) else v)
    db.commit()
    db.refresh(conv)
    return conv


@router.get("/conversations/{conv_id}/messages", response_model=list[schemas.MessageOut])
def conversation_messages(conv_id: int, user: models.User = Depends(current_user),
                          db: Session = Depends(get_db)):
    _conversation(db, user, conv_id)
    M = models.ChatMessage
    return db.scalars(select(M).where(M.conversation_id == conv_id).order_by(M.id)).all()


@router.delete("/conversations/{conv_id}", status_code=204)
def delete_conversation(conv_id: int, user: models.User = Depends(current_user),
                        db: Session = Depends(get_db)):
    conv = _conversation(db, user, conv_id)
    db.execute(delete(models.PendingAction).where(models.PendingAction.conversation_id == conv_id))
    db.execute(delete(models.ChatMessage).where(models.ChatMessage.conversation_id == conv_id))
    db.delete(conv)
    db.commit()


# ───── подтверждение действий, предложенных ИИ ─────
def _pending(db: Session, user: models.User, action_id: int) -> models.PendingAction:
    P = models.PendingAction
    pa = db.scalar(select(P).where(P.id == action_id, P.user_id == user.id))
    if pa is None or pa.status != "pending":
        raise HTTPException(404, "Действие не найдено или уже обработано")
    if pa.created_at < datetime.now(timezone.utc) - timedelta(minutes=ACTION_TTL_MIN):
        pa.status = "expired"
        db.commit()
        raise HTTPException(410, "Время подтверждения истекло, повторите запрос в чате")
    return pa


@router.post("/actions/{action_id}/confirm")
def confirm_action(action_id: int, user: models.User = Depends(current_user),
                   db: Session = Depends(get_db)):
    pa = _pending(db, user, action_id)
    try:
        text = apply_action(db, user, pa)
    except Exception as e:
        db.rollback()
        print("apply_action error:", type(e).__name__)
        raise HTTPException(400, "Не удалось выполнить действие")
    pa.status = "done"
    db.add(models.ChatMessage(conversation_id=pa.conversation_id, role="assistant", content=text))
    db.commit()
    return {"ok": True, "message": text}


@router.post("/actions/{action_id}/cancel")
def cancel_action(action_id: int, user: models.User = Depends(current_user),
                  db: Session = Depends(get_db)):
    pa = _pending(db, user, action_id)
    pa.status = "cancelled"
    db.commit()
    return {"ok": True}