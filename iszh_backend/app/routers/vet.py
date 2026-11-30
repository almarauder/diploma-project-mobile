from datetime import datetime, timezone

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app import models, schemas
from app.database import get_db

router = APIRouter(prefix="/vet", tags=["vet"])


def _commit(db: Session):
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(409, "Неверная ссылка (животное или пользователь не найдены)")


# ───── вакцинации ─────
@router.get("/vaccinations", response_model=list[schemas.VaccinationOut])
def list_vaccinations(animal_id: int | None = None, status: str | None = None,
                      db: Session = Depends(get_db)):
    q = select(models.Vaccination)
    if animal_id:
        q = q.where(models.Vaccination.animal_id == animal_id)
    if status:
        q = q.where(models.Vaccination.status == status)
    return db.scalars(q.order_by(models.Vaccination.planned_at)).all()


@router.post("/vaccinations", response_model=schemas.VaccinationOut, status_code=201)
def create_vaccination(data: schemas.VaccinationCreate, db: Session = Depends(get_db)):
    row = models.Vaccination(**data.model_dump(exclude_none=True))
    db.add(row)
    _commit(db)
    db.refresh(row)
    return row


@router.patch("/vaccinations/{vac_id}", response_model=schemas.VaccinationOut)
def update_vaccination(vac_id: int, data: schemas.VaccinationUpdate, db: Session = Depends(get_db)):
    row = db.get(models.Vaccination, vac_id)
    if not row:
        raise HTTPException(404, "Вакцинация не найдена")
    for k, v in data.model_dump(exclude_unset=True).items():
        setattr(row, k, v)
    _commit(db)
    db.refresh(row)
    return row


@router.post("/vaccinations/{vac_id}/done", response_model=schemas.VaccinationOut)
def mark_vaccination_done(vac_id: int, db: Session = Depends(get_db)):
    row = db.get(models.Vaccination, vac_id)
    if not row:
        raise HTTPException(404, "Вакцинация не найдена")
    row.done_at = datetime.now(timezone.utc)
    row.status = "done"
    db.commit()
    db.refresh(row)
    return row


# ───── осмотры ─────
@router.get("/inspections", response_model=list[schemas.InspectionOut])
def list_inspections(animal_id: int | None = None, db: Session = Depends(get_db)):
    q = select(models.Inspection)
    if animal_id:
        q = q.where(models.Inspection.animal_id == animal_id)
    return db.scalars(q.order_by(models.Inspection.inspected_at.desc())).all()


@router.post("/inspections", response_model=schemas.InspectionOut, status_code=201)
def create_inspection(data: schemas.InspectionCreate, db: Session = Depends(get_db)):
    row = models.Inspection(**data.model_dump(exclude_none=True))
    db.add(row)
    _commit(db)
    db.refresh(row)
    return row