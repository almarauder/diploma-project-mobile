from datetime import datetime

from fastapi import APIRouter, Depends, Header, HTTPException, Query
from sqlalchemy import select
from sqlalchemy.orm import Session

from typing import Annotated
from pydantic import Field

from app import models, schemas
from app.config import settings
from app.database import get_db
from app.security import accessible_animal_ids, current_user, get_animal_for, same

router = APIRouter(prefix="/telemetry", tags=["telemetry"])


def check_device_key(x_api_key: str = Header(...)):
    if not same(x_api_key, settings.DEVICE_API_KEY):
        raise HTTPException(401, "Неверный ключ устройства")


# ───── приём с устройства (M5Stack) ─────
@router.post("", response_model=schemas.TelemetryOut, status_code=201,
             dependencies=[Depends(check_device_key)])
def receive_point(data: schemas.TelemetryCreate, db: Session = Depends(get_db)):
    if not db.get(models.Animal, data.animal_id):
        raise HTTPException(404, "Животное не найдено")
    row = models.Telemetry(**data.model_dump(exclude_none=True))
    db.add(row)
    db.commit()
    db.refresh(row)
    return row


@router.post("/batch", status_code=201, dependencies=[Depends(check_device_key)])
def receive_batch(points: Annotated[list[schemas.TelemetryCreate], Field(max_length=500)], db: Session = Depends(get_db)):
    ids = {p.animal_id for p in points}
    existing = set(db.scalars(select(models.Animal.id).where(models.Animal.id.in_(ids))))
    rows = [models.Telemetry(**p.model_dump(exclude_none=True)) for p in points if p.animal_id in existing]
    db.add_all(rows)
    db.commit()
    return {"saved": len(rows), "skipped": len(points) - len(rows)}


# ───── чтение для приложения (только свои животные) ─────
@router.get("/last", response_model=list[schemas.TelemetryOut])
def last_points(user: models.User = Depends(current_user), db: Session = Depends(get_db)):
    T = models.Telemetry
    q = (select(T).where(T.animal_id.in_(accessible_animal_ids(user)))
         .distinct(T.animal_id).order_by(T.animal_id, T.recorded_at.desc()))
    return db.scalars(q).all()


@router.get("/animal/{animal_id}/last", response_model=schemas.TelemetryOut)
def last_point(animal_id: int, user: models.User = Depends(current_user), db: Session = Depends(get_db)):
    get_animal_for(db, user, animal_id)
    T = models.Telemetry
    row = db.scalar(select(T).where(T.animal_id == animal_id).order_by(T.recorded_at.desc()).limit(1))
    if not row:
        raise HTTPException(404, "Нет данных GPS")
    return row


@router.get("/animal/{animal_id}/history", response_model=list[schemas.TelemetryOut])
def history(animal_id: int, date_from: datetime | None = None, date_to: datetime | None = None,
            limit: int = Query(1000, le=10000),
            user: models.User = Depends(current_user), db: Session = Depends(get_db)):
    get_animal_for(db, user, animal_id)
    T = models.Telemetry
    q = select(T).where(T.animal_id == animal_id)
    if date_from:
        q = q.where(T.recorded_at >= date_from)
    if date_to:
        q = q.where(T.recorded_at <= date_to)
    return db.scalars(q.order_by(T.recorded_at).limit(limit)).all()