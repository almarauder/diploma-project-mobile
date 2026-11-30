from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy import or_, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app import models, schemas
from app.database import get_db

router = APIRouter(prefix="/animals", tags=["animals"])


def get_animal_or_404(db: Session, animal_id: int) -> models.Animal:
    animal = db.get(models.Animal, animal_id)
    if not animal:
        raise HTTPException(404, "Животное не найдено")
    return animal


@router.get("", response_model=list[schemas.AnimalOut])
def list_animals(
    owner_id: int | None = None,
    farm_id: int | None = None,
    pen_id: int | None = None,
    species_id: int | None = None,
    status: str | None = None,
    search: str | None = None,
    skip: int = 0,
    limit: int = Query(100, le=500),
    db: Session = Depends(get_db),
):
    q = select(models.Animal)
    if owner_id:
        q = q.where(models.Animal.owner_id == owner_id)
    if farm_id:
        q = q.where(models.Animal.farm_id == farm_id)
    if pen_id:
        q = q.where(models.Animal.pen_id == pen_id)
    if species_id:
        q = q.where(models.Animal.species_id == species_id)
    if status:
        q = q.where(models.Animal.status == status)
    if search:
        like = f"%{search}%"
        q = q.where(or_(
            models.Animal.name.ilike(like),
            models.Animal.tag_number.ilike(like),
            models.Animal.inj_number.ilike(like),
        ))
    q = q.order_by(models.Animal.id).offset(skip).limit(limit)
    return db.scalars(q).all()


# Скан бирки: ищем по RFID, ИНЖ или номеру бирки
@router.get("/by-tag/{code}", response_model=schemas.AnimalOut)
def get_by_tag(code: str, db: Session = Depends(get_db)):
    animal = db.scalar(select(models.Animal).where(or_(
        models.Animal.rfid_chip == code,
        models.Animal.inj_number == code,
        models.Animal.tag_number == code,
    )))
    if not animal:
        raise HTTPException(404, "Бирка не найдена")
    return animal


# Полная карточка: данные ИСЖ + наша информация (ферма, загон, вес, GPS, история)
@router.get("/{animal_id}/card", response_model=schemas.AnimalCard)
def animal_card(animal_id: int, db: Session = Depends(get_db)):
    a = get_animal_or_404(db, animal_id)
    card = schemas.AnimalCard.model_validate(a)

    if a.species_id:
        card.species_name = db.scalar(
            select(models.Species.name_ru).where(models.Species.id == a.species_id))
    if a.breed_id:
        card.breed_name = db.scalar(
            select(models.Breed.name_ru).where(models.Breed.id == a.breed_id))
    if a.owner_id:
        owner = db.get(models.User, a.owner_id)
        if owner:
            card.owner_name, card.owner_phone = owner.full_name, owner.phone
    if a.farm_id:
        farm = db.get(models.Farm, a.farm_id)
        card.farm_name = farm.name if farm else None
    if a.pen_id:
        pen = db.get(models.Pen, a.pen_id)
        card.pen_name = pen.name if pen else None

    card.weights.sort(key=lambda w: w.measured_at)
    card.last_weight_kg = card.weights[-1].weight_kg if card.weights else None
    card.movements.sort(key=lambda m: m.movement_date, reverse=True)

    gps = db.scalar(select(models.Telemetry)
                    .where(models.Telemetry.animal_id == animal_id)
                    .order_by(models.Telemetry.recorded_at.desc()).limit(1))
    card.last_gps = schemas.TelemetryOut.model_validate(gps) if gps else None
    return card


@router.get("/{animal_id}", response_model=schemas.AnimalOut)
def get_animal(animal_id: int, db: Session = Depends(get_db)):
    return get_animal_or_404(db, animal_id)


@router.post("", response_model=schemas.AnimalOut, status_code=201)
def create_animal(data: schemas.AnimalCreate, db: Session = Depends(get_db)):
    animal = models.Animal(**data.model_dump(exclude_none=True))
    db.add(animal)
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(409, "Номер ИНЖ / RFID уже существует или неверная ссылка (вид, порода, хозяйство)")
    db.refresh(animal)
    return animal


@router.patch("/{animal_id}", response_model=schemas.AnimalOut)
def update_animal(animal_id: int, data: schemas.AnimalUpdate, db: Session = Depends(get_db)):
    animal = get_animal_or_404(db, animal_id)
    for key, value in data.model_dump(exclude_unset=True).items():
        setattr(animal, key, value)
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(409, "Конфликт уникальных значений или неверная ссылка")
    db.refresh(animal)
    return animal


@router.delete("/{animal_id}", status_code=204)
def delete_animal(animal_id: int, db: Session = Depends(get_db)):
    animal = get_animal_or_404(db, animal_id)
    db.delete(animal)
    db.commit()


# ───── вес ─────
@router.get("/{animal_id}/weights", response_model=list[schemas.WeightOut])
def list_weights(animal_id: int, db: Session = Depends(get_db)):
    get_animal_or_404(db, animal_id)
    q = (select(models.WeightHistory)
         .where(models.WeightHistory.animal_id == animal_id)
         .order_by(models.WeightHistory.measured_at))
    return db.scalars(q).all()


@router.post("/{animal_id}/weights", response_model=schemas.WeightOut, status_code=201)
def add_weight(animal_id: int, data: schemas.WeightCreate, db: Session = Depends(get_db)):
    get_animal_or_404(db, animal_id)
    row = models.WeightHistory(animal_id=animal_id, **data.model_dump(exclude_none=True))
    db.add(row)
    db.commit()
    db.refresh(row)
    return row


# ───── перемещения ─────
@router.get("/{animal_id}/movements", response_model=list[schemas.MovementOut])
def list_movements(animal_id: int, db: Session = Depends(get_db)):
    get_animal_or_404(db, animal_id)
    q = (select(models.Movement)
         .where(models.Movement.animal_id == animal_id)
         .order_by(models.Movement.movement_date.desc()))
    return db.scalars(q).all()


@router.post("/{animal_id}/movements", response_model=schemas.MovementOut, status_code=201)
def add_movement(animal_id: int, data: schemas.MovementCreate, db: Session = Depends(get_db)):
    animal = get_animal_or_404(db, animal_id)
    payload = data.model_dump(exclude_none=True)
    payload.setdefault("from_owner_id", animal.owner_id)   # "от кого" по умолчанию — текущий владелец
    mv = models.Movement(animal_id=animal_id, **payload)
    db.add(mv)
    if data.to_owner_id:                                   # передача новому владельцу
        animal.owner_id = data.to_owner_id
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(409, "Неверный владелец или код КАТО")
    db.refresh(mv)
    return mv