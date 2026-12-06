import calendar
from datetime import date, datetime, timedelta, timezone
from zoneinfo import ZoneInfo

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy import func, or_, select
from sqlalchemy.orm import Session

from app import models, schemas
from app.database import get_db
from app.security import accessible_animal_ids, current_user, get_animal_for, is_staff

router = APIRouter(prefix="/tasks", tags=["tasks"])

TZ = ZoneInfo("Asia/Almaty")
MAX_TASKS_PER_USER = 1000
ORDER = {"overdue": 0, "upcoming": 1, "done": 2}
FAR = datetime.max.replace(tzinfo=timezone.utc)


def aware(dt, default=timezone.utc):
    if dt is None:
        return None
    return dt if dt.tzinfo else dt.replace(tzinfo=default)


def _status(done_at, due_at, now) -> str:
    if done_at:
        return "done"
    if due_at and aware(due_at) < now:
        return "overdue"
    return "upcoming"


def _label(inj, name) -> str | None:
    return " ".join(filter(None, [inj, f"({name})" if name else None])) or None


def _next_due_at(due_at: datetime, rule: str | None) -> datetime | None:
    dt = aware(due_at, TZ)
    if rule == "daily":
        return dt + timedelta(days=1)
    if rule == "weekly":
        return dt + timedelta(weeks=1)
    if rule == "monthly":
        year = dt.year + (dt.month // 12)
        month = (dt.month % 12) + 1
        day = min(dt.day, calendar.monthrange(year, month)[1])
        return dt.replace(year=year, month=month, day=day)
    if rule == "yearly":
        year = dt.year + 1
        day = min(dt.day, calendar.monthrange(year, dt.month)[1])
        return dt.replace(year=year, day=day)
    return None


def _task_out(t: models.Task, inj, name, now) -> schemas.TaskOut:
    return schemas.TaskOut(
        id=f"t-{t.id}",
        source="task",
        kind=t.kind,
        title=t.title,
        location=t.location,
        remind_before=t.remind_before,
        repeat_rule=t.repeat_rule,
        note=t.note,
        due_at=aware(t.due_at),
        done_at=aware(t.done_at),
        status=_status(t.done_at, t.due_at, now),
        animal_id=t.animal_id,
        animal_label=_label(inj, name),
        can_complete=True,
    )


def task_items(db: Session, user: models.User, now=None) -> list[schemas.TaskOut]:
    now = now or datetime.now(timezone.utc)
    T, V, A = models.Task, models.Vaccination, models.Animal
    items = []
    rows = db.execute(
        select(T, A.inj_number, A.name)
        .outerjoin(A, A.id == T.animal_id)
        .where(T.user_id == user.id)
    ).all()
    for t, inj, name in rows:
        items.append(_task_out(t, inj, name, now))

    vq = (
        select(V, A.inj_number, A.name)
        .join(A, A.id == V.animal_id)
        .where(
            V.animal_id.in_(accessible_animal_ids(user)),
            or_(V.status == "planned", V.done_at > now - timedelta(days=30)),
        )
    )
    for v, inj, name in db.execute(vq).all():
        finished = v.status == "done"
        done_at = (v.done_at or v.planned_at or now) if finished else None
        items.append(
            schemas.TaskOut(
                id=f"v-{v.id}",
                source="vaccination",
                kind="vaccination",
                title=f"Вакцинация: {v.vaccine_name}",
                note=v.note,
                due_at=aware(v.planned_at),
                done_at=aware(done_at),
                status=_status(done_at, v.planned_at, now),
                animal_id=v.animal_id,
                animal_label=_label(inj, name),
                can_complete=is_staff(user) and not finished,
            )
        )
    return items


def sort_items(items: list[schemas.TaskOut]) -> None:
    items.sort(
        key=lambda i: (2, -(i.done_at.timestamp() if i.done_at else 0))
        if i.status == "done"
        else (ORDER[i.status], i.due_at or FAR)
    )


def _own(db: Session, user: models.User, task_id: int) -> models.Task:
    t = db.scalar(
        select(models.Task).where(models.Task.id == task_id, models.Task.user_id == user.id)
    )
    if t is None:
        raise HTTPException(404, "Задача не найдена")
    return t


def _one(db: Session, t: models.Task) -> schemas.TaskOut:
    inj = name = None
    if t.animal_id:
        row = db.execute(
            select(models.Animal.inj_number, models.Animal.name).where(
                models.Animal.id == t.animal_id
            )
        ).first()
        inj, name = (row[0], row[1]) if row else (None, None)
    return _task_out(t, inj, name, datetime.now(timezone.utc))


@router.get("", response_model=list[schemas.TaskOut])
def list_tasks(
    status: str = Query("all", pattern="^(all|upcoming|overdue|done)$"),
    kind: str | None = None,
    on_date: date | None = Query(None, alias="date"),
    limit: int = Query(50, le=200),
    offset: int = 0,
    user: models.User = Depends(current_user),
    db: Session = Depends(get_db),
):
    items = task_items(db, user)
    if status != "all":
        items = [i for i in items if i.status == status]
    if kind:
        items = [i for i in items if i.kind == kind]
    if on_date:
        items = [
            i for i in items
            if i.due_at and i.due_at.astimezone(TZ).date() == on_date
        ]
    sort_items(items)
    return items[offset : offset + limit]


@router.get("/summary")
def tasks_summary(user: models.User = Depends(current_user), db: Session = Depends(get_db)):
    items = task_items(db, user)
    return {s: sum(1 for i in items if i.status == s) for s in ("overdue", "upcoming", "done")}


@router.post("", response_model=schemas.TaskOut, status_code=201)
def create_task(
    data: schemas.TaskCreate,
    user: models.User = Depends(current_user),
    db: Session = Depends(get_db),
):
    count = db.scalar(
        select(func.count()).select_from(models.Task).where(models.Task.user_id == user.id)
    )
    if count >= MAX_TASKS_PER_USER:
        raise HTTPException(429, "Достигнут лимит задач")
    if data.animal_id:
        get_animal_for(db, user, data.animal_id)
    t = models.Task(
        user_id=user.id,
        animal_id=data.animal_id,
        kind=data.kind,
        title=data.title.strip(),
        location=data.location,
        remind_before=data.remind_before,
        repeat_rule=data.repeat_rule,
        note=data.note,
        due_at=aware(data.due_at, TZ),
    )
    db.add(t)
    db.commit()
    db.refresh(t)
    return _one(db, t)


@router.patch("/{task_id}", response_model=schemas.TaskOut)
def update_task(
    task_id: int,
    data: schemas.TaskUpdate,
    user: models.User = Depends(current_user),
    db: Session = Depends(get_db),
):
    t = _own(db, user, task_id)
    updates = data.model_dump(exclude_unset=True)
    for k in ("title", "kind", "due_at", "remind_before", "repeat_rule"):
        if k in updates and updates[k] is None:
            updates.pop(k)
    if "due_at" in updates:
        updates["due_at"] = aware(updates["due_at"], TZ)
    if "title" in updates:
        updates["title"] = updates["title"].strip()
    for k, v in updates.items():
        setattr(t, k, v)
    db.commit()
    db.refresh(t)
    return _one(db, t)


@router.post("/{task_id}/complete", response_model=schemas.TaskOut)
def complete_task(
    task_id: int,
    user: models.User = Depends(current_user),
    db: Session = Depends(get_db),
):
    t = _own(db, user, task_id)
    if t.done_at is None:
        t.done_at = datetime.now(timezone.utc)
        next_due = _next_due_at(t.due_at, t.repeat_rule)
        if next_due is not None:
            db.add(
                models.Task(
                    user_id=t.user_id,
                    animal_id=t.animal_id,
                    kind=t.kind,
                    title=t.title,
                    location=t.location,
                    remind_before=t.remind_before,
                    repeat_rule=t.repeat_rule,
                    note=t.note,
                    due_at=next_due,
                )
            )
    db.commit()
    db.refresh(t)
    return _one(db, t)


@router.post("/{task_id}/reopen", response_model=schemas.TaskOut)
def reopen_task(
    task_id: int,
    user: models.User = Depends(current_user),
    db: Session = Depends(get_db),
):
    t = _own(db, user, task_id)
    t.done_at = None
    db.commit()
    db.refresh(t)
    return _one(db, t)


@router.delete("/{task_id}", status_code=204)
def delete_task(
    task_id: int,
    user: models.User = Depends(current_user),
    db: Session = Depends(get_db),
):
    db.delete(_own(db, user, task_id))
    db.commit()
