from datetime import datetime, timedelta, timezone

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy import func, select, update
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.orm import Session

from app import models, schemas
from app.database import get_db
from app.security import accessible_animal_ids, current_user, is_staff

router = APIRouter(prefix="/notifications", tags=["notifications"])
OVERDUE_WINDOW_DAYS = 60


def push_notification(
    db: Session,
    user_id: int,
    kind: str,
    title: str,
    body: str | None = None,
    animal_id: int | None = None,
    dedupe_key: str | None = None,
) -> None:
    """Безопасно записывает уведомление в БД без дублей."""
    if not user_id:
        return
    key = dedupe_key or f"{kind}-{user_id}-{int(datetime.now(timezone.utc).timestamp())}"
    stmt = (
        pg_insert(models.Notification.__table__)
        .values(
            user_id=user_id,
            kind=kind[:20],
            title=title,
            body=body,
            animal_id=animal_id,
            dedupe_key=key[:100],
        )
        .on_conflict_do_nothing(index_elements=["user_id", "dedupe_key"])
    )
    db.execute(stmt)


def refresh_notifications(db: Session, user: models.User) -> None:
    """Создаёт уведомления о предстоящих/просроченных событиях. Повторный вызов дублей не даёт."""
    now = datetime.now(timezone.utc)
    since = now - timedelta(days=OVERDUE_WINDOW_DAYS)
    tomorrow_end = now + timedelta(hours=36)
    T, V, A = models.Task, models.Vaccination, models.Animal
    rows = []

    # 1. Задачи (включая осмотры: «Животному нужен осмотр»)
    for t in db.scalars(select(T).where(T.user_id == user.id, T.done_at.is_(None),
                                        T.due_at <= tomorrow_end, T.due_at > since).limit(50)):
        if t.kind == "inspection":
            rows.append({
                "user_id": user.id,
                "kind": "inspection",
                "title": "Животному нужен осмотр",
                "body": t.title,
                "animal_id": t.animal_id,
                "dedupe_key": f"task-insp-{t.id}",
            })
        elif t.due_at < now:
            rows.append({
                "user_id": user.id,
                "kind": "task",
                "title": "Просрочена задача",
                "body": t.title,
                "animal_id": t.animal_id,
                "dedupe_key": f"overdue-task-{t.id}",
            })

    # 2. Вакцинации (завтра или просрочены: «Вакцинация от ... завтра»)
    vq = (
        select(V, A.inj_number, A.tag_number)
        .join(A, A.id == V.animal_id)
        .where(
            V.animal_id.in_(accessible_animal_ids(user)),
            func.lower(V.status) == "planned",
            V.planned_at <= tomorrow_end,
            V.planned_at > since,
        )
        .limit(50)
    )
    if is_staff(user):
        vq = vq.where(V.vet_id == user.id)

    for v, inj, tag in db.execute(vq):
        label = inj or tag or f"ID {v.animal_id}"
        planned_dt = v.planned_at.replace(tzinfo=timezone.utc) if v.planned_at.tzinfo is None else v.planned_at
        if planned_dt >= now:
            when_str = planned_dt.strftime("%d.%m, %H:%M")
            rows.append({
                "user_id": user.id,
                "kind": "vaccination",
                "title": f"Вакцинация ({v.vaccine_name}) скоро",
                "body": f"{when_str} · Бирка №{label}",
                "animal_id": v.animal_id,
                "dedupe_key": f"upcoming-vac-{v.id}",
            })
        else:
            rows.append({
                "user_id": user.id,
                "kind": "vaccination",
                "title": "Просрочена вакцинация",
                "body": f"{v.vaccine_name} · Бирка №{label}",
                "animal_id": v.animal_id,
                "dedupe_key": f"overdue-vac-{v.id}",
            })

    if rows:
        db.execute(
            pg_insert(models.Notification.__table__)
            .values(rows)
            .on_conflict_do_nothing(index_elements=["user_id", "dedupe_key"])
        )
        db.commit()


def unread_count(db: Session, user: models.User) -> int:
    N = models.Notification
    return db.scalar(select(func.count()).select_from(N).where(N.user_id == user.id, N.is_read.is_(False)))


@router.get("", response_model=list[schemas.NotificationOut])
def list_notifications(status: str = Query("all", pattern="^(all|unread|read)$"),
                       limit: int = Query(50, le=100), offset: int = 0,
                       user: models.User = Depends(current_user), db: Session = Depends(get_db)):
    refresh_notifications(db, user)
    N = models.Notification
    q = select(N).where(N.user_id == user.id)
    if status == "unread":
        q = q.where(N.is_read.is_(False))
    elif status == "read":
        q = q.where(N.is_read.is_(True))
    return db.scalars(q.order_by(N.created_at.desc(), N.id.desc()).offset(offset).limit(limit)).all()


@router.get("/unread-count")
def get_unread_count(user: models.User = Depends(current_user), db: Session = Depends(get_db)):
    refresh_notifications(db, user)
    return {"count": unread_count(db, user)}


@router.post("/read-all")
def read_all(user: models.User = Depends(current_user), db: Session = Depends(get_db)):
    N = models.Notification
    db.execute(update(N).where(N.user_id == user.id, N.is_read.is_(False)).values(is_read=True))
    db.commit()
    return {"ok": True}


@router.post("/{notification_id}/read")
def mark_read(notification_id: int, user: models.User = Depends(current_user),
              db: Session = Depends(get_db)):
    N = models.Notification
    n = db.scalar(select(N).where(N.id == notification_id, N.user_id == user.id))
    if n is None:
        raise HTTPException(404, "Уведомление не найдено")
    n.is_read = True
    db.commit()
    return {"ok": True}
