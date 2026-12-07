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

REMIND_DELTAS = {
    "at_time": timedelta(0),
    "15m": timedelta(minutes=15),
    "1h": timedelta(hours=1),
    "1d": timedelta(days=1),
}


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
    lookahead = now + timedelta(days=2)
    T, V, A = models.Task, models.Vaccination, models.Animal
    rows = []

    # 1. Задачи: напоминания по расписанию + просроченные
    for t in db.scalars(select(T).where(T.user_id == user.id, T.done_at.is_(None),
                                        T.due_at <= lookahead, T.due_at > since).limit(100)):
        loc_part = f" · {t.location}" if getattr(t, "location", None) else ""

        # А) Проверяем сработавшее напоминание (В момент события / За 15 мин / За 1 час / За 1 день)
        delta = REMIND_DELTAS.get(getattr(t, "remind_before", "none"))
        if delta is not None and (t.due_at - delta) <= now <= t.due_at:
            due_local = t.due_at.astimezone(timezone(timedelta(hours=5))).strftime("%d.%m в %H:%M")
            rows.append({
                "user_id": user.id,
                "kind": "inspection" if t.kind == "inspection" else "task",
                "title": f"Напоминание: {t.title}",
                "body": f"Срок: {due_local}{loc_part}",
                "animal_id": t.animal_id,
                "dedupe_key": f"remind-task-{t.id}",
            })

        # Б) Если срок уже прошёл — уведомление о просрочке
        if t.due_at < now:
            rows.append({
                "user_id": user.id,
                "kind": "inspection" if t.kind == "inspection" else "task",
                "title": "Животному нужен осмотр" if t.kind == "inspection" else "Просрочена задача",
                "body": f"{t.title}{loc_part}",
                "animal_id": t.animal_id,
                "dedupe_key": f"overdue-task-{t.id}",
            })

    # 2. Вакцинации (завтра или просрочены)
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
    if user.role == "vet":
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

    # 3. Мягкое напоминание о контрольном взвешивании (не чаще 1 раза в месяц на хозяйство)
    month_bucket = now.strftime("%Y-%m")
    last_weight_dt = db.scalar(
        select(func.max(models.WeightHistory.measured_at))
        .where(models.WeightHistory.animal_id.in_(accessible_animal_ids(user)))
    )
    if last_weight_dt:
        lw_aware = last_weight_dt.replace(tzinfo=timezone.utc) if last_weight_dt.tzinfo is None else last_weight_dt
        if (now - lw_aware) > timedelta(days=30):
            rows.append({
                "user_id": user.id,
                "kind": "weighing_reminder",
                "title": "Пора обновить вес поголовья",
                "body": "Прошло больше 30 дней с последнего взвешивания",
                "animal_id": None,
                "dedupe_key": f"weighing-monthly-{user.id}-{month_bucket}",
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