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


def refresh_notifications(db: Session, user: models.User) -> None:
    """Создаёт уведомления о просроченном. Повторный вызов дублей не даёт."""
    now = datetime.now(timezone.utc)
    since = now - timedelta(days=OVERDUE_WINDOW_DAYS)
    T, V, A = models.Task, models.Vaccination, models.Animal
    rows = []

    for t in db.scalars(select(T).where(T.user_id == user.id, T.done_at.is_(None),
                                        T.due_at < now, T.due_at > since).limit(50)):
        rows.append({"user_id": user.id, "kind": "task", "title": "Просрочена задача",
                     "body": t.title, "animal_id": t.animal_id, "dedupe_key": f"overdue-task-{t.id}"})

    vq = (select(V, A.inj_number).join(A, A.id == V.animal_id)
          .where(V.animal_id.in_(accessible_animal_ids(user)), V.status == "planned",
                 V.planned_at < now, V.planned_at > since).limit(50))
    if is_staff(user):
        vq = vq.where(V.vet_id == user.id)          # ветеринару только его вакцинации, не всей системы
    for v, inj in db.execute(vq):
        rows.append({"user_id": user.id, "kind": "vaccination", "title": "Просрочена вакцинация",
                     "body": f"{v.vaccine_name} · {inj or v.animal_id}", "animal_id": v.animal_id,
                     "dedupe_key": f"overdue-vac-{v.id}"})

    if rows:
        db.execute(pg_insert(models.Notification.__table__).values(rows)
                   .on_conflict_do_nothing(index_elements=["user_id", "dedupe_key"]))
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