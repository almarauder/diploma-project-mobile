from fastapi import APIRouter, Depends
from sqlalchemy import select
from sqlalchemy.orm import Session

from app import models, schemas
from app.database import get_db

router = APIRouter(prefix="/reference", tags=["reference"])


@router.get("/species", response_model=list[schemas.SpeciesOut])
def species(db: Session = Depends(get_db)):
    return db.scalars(select(models.Species).order_by(models.Species.name_ru)).all()


@router.get("/breeds", response_model=list[schemas.BreedOut])
def breeds(species_id: int | None = None, db: Session = Depends(get_db)):
    q = select(models.Breed)
    if species_id:
        q = q.where(models.Breed.species_id == species_id)
    return db.scalars(q.order_by(models.Breed.name_ru)).all()


@router.get("/kato", response_model=list[schemas.KatoOut])
def kato(parent_code: str | None = None, db: Session = Depends(get_db)):
    q = select(models.Kato)
    q = q.where(models.Kato.parent_code == parent_code) if parent_code \
        else q.where(models.Kato.parent_code.is_(None))
    return db.scalars(q.order_by(models.Kato.name_ru)).all()


@router.get("/farms", response_model=list[schemas.FarmOut])
def farms(owner_id: int | None = None, db: Session = Depends(get_db)):
    q = select(models.Farm)
    if owner_id:
        q = q.where(models.Farm.owner_id == owner_id)
    return db.scalars(q).all()


@router.get("/pens", response_model=list[schemas.PenOut])
def pens(farm_id: int | None = None, db: Session = Depends(get_db)):
    q = select(models.Pen)
    if farm_id:
        q = q.where(models.Pen.farm_id == farm_id)
    return db.scalars(q).all()