from datetime import datetime

from fastapi import APIRouter, Depends, Header, HTTPException, Query
from sqlalchemy import select
from sqlalchemy.orm import Session

from app import models, schemas
from app.config import settings
from app.database import get_db

router = APIRouter(prefix="/telemetry", tags=["telemetry"])


def check_device_key(x_api_key: str = Header(...)):
    if x_api_key != settings.DEVICE_API_KEY:
        raise HTTPException(401, "Неверный ключ устройства")


# Приём одной GPS-точки с M5Stack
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


# Пакет точек (если устройство копило их без связи)
@router.post("/batch", status_code=201, dependencies=[Depends(check_device_key)])
def receive_batch(points: list[schemas.TelemetryCreate], db: Session = Depends(get_db)):
    ids = {p.animal_id for p in points}
    existing = set(db.scalars(select(models.Animal.id).where(models.Animal.id.in_(ids))))
    rows = [models.Telemetry(**p.model_dump(exclude_none=True))
            for p in points if p.animal_id in existing]
    db.add_all(rows)
    db.commit()
    return {"saved": len(rows), "skipped": len(points) - len(rows)}


# Последняя точка по каждому животному (для карты во Flutter)
@router.get("/last", response_model=list[schemas.TelemetryOut])
def last_points(db: Session = Depends(get_db)):
    q = (select(models.Telemetry)
         .distinct(models.Telemetry.animal_id)
         .order_by(models.Telemetry.animal_id, models.Telemetry.recorded_at.desc()))
    return db.scalars(q).all()


@router.get("/animal/{animal_id}/last", response_model=schemas.TelemetryOut)
def last_point(animal_id: int, db: Session = Depends(get_db)):
    q = (select(models.Telemetry)
         .where(models.Telemetry.animal_id == animal_id)
         .order_by(models.Telemetry.recorded_at.desc()).limit(1))
    row = db.scalar(q)
    if not row:
        raise HTTPException(404, "Нет данных GPS")
    return row


# История маршрута
@router.get("/animal/{animal_id}/history", response_model=list[schemas.TelemetryOut])
def history(animal_id: int, date_from: datetime | None = None, date_to: datetime | None = None,
            limit: int = Query(1000, le=10000), db: Session = Depends(get_db)):
    q = select(models.Telemetry).where(models.Telemetry.animal_id == animal_id)
    if date_from:
        q = q.where(models.Telemetry.recorded_at >= date_from)
    if date_to:
        q = q.where(models.Telemetry.recorded_at <= date_to)
    return db.scalars(q.order_by(models.Telemetry.recorded_at).limit(limit)).all()