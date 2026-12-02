from datetime import datetime, timezone

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app import models, schemas
from app.database import get_db
from app.security import accessible_animal_ids, current_user, get_animal_for, is_staff

router = APIRouter(prefix="/vet", tags=["vet"])


def _commit(db: Session):
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(409, "Неверная ссылка (животное или пользователь не найдены)")


def _staff_only(user: models.User, what: str):
    if not is_staff(user):
        raise HTTPException(403, f"{what} может только ветеринар или администратор")


def _vaccination_for(db: Session, user: models.User, vac_id: int) -> models.Vaccination:
    V = models.Vaccination
    row = db.scalar(select(V).where(V.id == vac_id, V.animal_id.in_(accessible_animal_ids(user))))
    if not row:
        raise HTTPException(404, "Вакцинация не найдена")
    return row


# ───── вакцинации ─────
@router.get("/vaccinations", response_model=list[schemas.VaccinationOut])
def list_vaccinations(animal_id: int | None = None, status: str | None = None,
                      user: models.User = Depends(current_user), db: Session = Depends(get_db)):
    V = models.Vaccination
    q = select(V).where(V.animal_id.in_(accessible_animal_ids(user)))
    if animal_id:
        q = q.where(V.animal_id == animal_id)
    if status:
        q = q.where(V.status == status)
    return db.scalars(q.order_by(V.planned_at)).all()


@router.post("/vaccinations", response_model=schemas.VaccinationOut, status_code=201)
def create_vaccination(data: schemas.VaccinationCreate, user: models.User = Depends(current_user),
                       db: Session = Depends(get_db)):
    get_animal_for(db, user, data.animal_id)
    payload = data.model_dump(exclude_none=True)
    if payload.get("status") == "done" or payload.get("done_at"):
        _staff_only(user, "Отметить вакцинацию выполненной")
    if is_staff(user):
        payload.setdefault("vet_id", user.id)
    row = models.Vaccination(**payload)
    db.add(row)
    _commit(db)
    db.refresh(row)
    return row


@router.patch("/vaccinations/{vac_id}", response_model=schemas.VaccinationOut)
def update_vaccination(vac_id: int, data: schemas.VaccinationUpdate,
                       user: models.User = Depends(current_user), db: Session = Depends(get_db)):
    row = _vaccination_for(db, user, vac_id)
    updates = data.model_dump(exclude_unset=True)
    if updates.get("status") == "done" or "done_at" in updates or "certificate_num" in updates:
        _staff_only(user, "Отметить вакцинацию выполненной")
    for k, v in updates.items():
        setattr(row, k, v)
    _commit(db)
    db.refresh(row)
    return row


@router.post("/vaccinations/{vac_id}/done", response_model=schemas.VaccinationOut)
def mark_vaccination_done(vac_id: int, user: models.User = Depends(current_user),
                          db: Session = Depends(get_db)):
    _staff_only(user, "Отметить вакцинацию выполненной")
    row = _vaccination_for(db, user, vac_id)
    row.done_at = datetime.now(timezone.utc)
    row.status = "done"
    row.vet_id = row.vet_id or user.id
    db.commit()
    db.refresh(row)
    return row


# ───── осмотры ─────
@router.get("/inspections", response_model=list[schemas.InspectionOut])
def list_inspections(animal_id: int | None = None, user: models.User = Depends(current_user),
                     db: Session = Depends(get_db)):
    I = models.Inspection
    q = select(I).where(I.animal_id.in_(accessible_animal_ids(user)))
    if animal_id:
        q = q.where(I.animal_id == animal_id)
    return db.scalars(q.order_by(I.inspected_at.desc())).all()


@router.post("/inspections", response_model=schemas.InspectionOut, status_code=201)
def create_inspection(data: schemas.InspectionCreate, user: models.User = Depends(current_user),
                      db: Session = Depends(get_db)):
    _staff_only(user, "Создавать осмотры")
    get_animal_for(db, user, data.animal_id)
    payload = data.model_dump(exclude_none=True)
    payload["inspector_id"] = user.id
    row = models.Inspection(**payload)
    db.add(row)
    _commit(db)
    db.refresh(row)
    return row