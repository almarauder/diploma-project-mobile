from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app import models, schemas
from app.database import get_db
from app.security import accessible_farm_ids, current_user, is_staff

router = APIRouter(prefix="/reference", tags=["reference"])


def _resolve_kato_full_name(db: Session, kato_code: str | None) -> str | None:
    if not kato_code:
        return None
    parts = []
    code = kato_code
    for _ in range(4):  # защита от циклов: село -> район -> область
        node = db.get(models.Kato, code)
        if not node:
            break
        parts.append(node.name_ru)
        if not node.parent_code:
            break
        code = node.parent_code
    return ", ".join(reversed(parts)) if parts else None


def _get_farm_for_user(db: Session, user: models.User, farm_id: int) -> models.Farm:
    """Проверка доступа на просмотр хозяйства (владелец, работник фермы, допущенный ветврач, qa_admin)."""
    farm = db.scalar(
        select(models.Farm).where(
            models.Farm.id == farm_id,
            models.Farm.id.in_(accessible_farm_ids(user)),
        )
    )
    if not farm:
        raise HTTPException(404, "Хозяйство не найдено или нет доступа")
    return farm


def _get_owned_farm(db: Session, user: models.User, farm_id: int) -> models.Farm:
    """Проверка прав на изменение хозяйства и управление загонами (только владелец или qa_admin)."""
    farm = db.get(models.Farm, farm_id)
    if not farm:
        raise HTTPException(404, "Хозяйство не найдено")
    if not is_staff(user) and farm.owner_id != user.id:
        raise HTTPException(403, "Изменять данные хозяйства и загоны может только владелец")
    return farm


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


# ───── Хозяйства и Паспорт хозяйства ─────
@router.get("/farms", response_model=list[schemas.FarmOut])
def farms(
    owner_id: int | None = None,
    user: models.User = Depends(current_user),
    db: Session = Depends(get_db),
):
    q = select(models.Farm).where(models.Farm.id.in_(accessible_farm_ids(user)))
    if owner_id:
        q = q.where(models.Farm.owner_id == owner_id)

    rows = db.scalars(q.order_by(models.Farm.id)).all()
    result = []
    for f in rows:
        cnt = db.scalar(
            select(func.count()).select_from(models.Animal)
            .where(models.Animal.farm_id == f.id, models.Animal.status == "ACTIVE")
        ) or 0
        out = schemas.FarmOut.model_validate(f)
        out.region_name = _resolve_kato_full_name(db, f.kato_code)
        out.animals_count = cnt
        result.append(out)
    return result


@router.post("/farms", response_model=schemas.FarmOut, status_code=201)
def create_farm(
    data: schemas.FarmCreate,
    user: models.User = Depends(current_user),
    db: Session = Depends(get_db),
):
    if user.role not in ("owner", "qa_admin"):
        raise HTTPException(403, "Создавать хозяйство может только владелец")

    kato_code = data.kato_code or user.kato_code
    if kato_code and not db.get(models.Kato, kato_code):
        raise HTTPException(400, "Выбран несуществующий регион КАТО")
    farm = models.Farm(
        name=data.name.strip(),
        farm_type=data.farm_type,
        address_note=data.address_note,
        owner_id=user.id,
        kato_code=kato_code,
    )
    db.add(farm)
    db.commit()
    db.refresh(farm)
    out = schemas.FarmOut.model_validate(farm)
    out.region_name = _resolve_kato_full_name(db, farm.kato_code)
    return out


@router.get("/farms/{farm_id}/passport", response_model=schemas.FarmPassportOut)
def farm_passport(
    farm_id: int,
    user: models.User = Depends(current_user),
    db: Session = Depends(get_db),
):
    farm = _get_farm_for_user(db, user, farm_id)
    A, S = models.Animal, models.Species

    rows = db.execute(
        select(A.species_id, S.name_ru, func.count(A.id))
        .outerjoin(S, S.id == A.species_id)
        .where(A.farm_id == farm.id, A.status == "ACTIVE")
        .group_by(A.species_id, S.name_ru)
    ).all()

    total = sum(r[2] for r in rows)
    breakdown = []
    for sp_id, sp_name, cnt in sorted(rows, key=lambda x: x[2], reverse=True):
        pct = round((cnt / total) * 100, 1) if total > 0 else 0.0
        breakdown.append(schemas.SpeciesBreakdownItem(
            species_id=sp_id,
            species_name=sp_name or "Прочие",
            count=cnt,
            percent=pct,
        ))

    pens_cnt = db.scalar(select(func.count()).select_from(models.Pen).where(models.Pen.farm_id == farm.id)) or 0
    docs_cnt = db.scalar(select(func.count()).select_from(models.FarmDocument).where(models.FarmDocument.farm_id == farm.id)) or 0

    return schemas.FarmPassportOut(
        id=farm.id,
        name=farm.name,
        farm_type=farm.farm_type,
        address_note=farm.address_note,
        owner_id=farm.owner_id,
        kato_code=farm.kato_code,
        region_name=_resolve_kato_full_name(db, farm.kato_code),
        animals_count=total,
        pens_count=pens_cnt,
        documents_count=docs_cnt,
        species_breakdown=breakdown,
    )


@router.patch("/farms/{farm_id}", response_model=schemas.FarmOut)
def update_farm(
    farm_id: int,
    data: schemas.FarmUpdate,
    user: models.User = Depends(current_user),
    db: Session = Depends(get_db),
):
    farm = _get_owned_farm(db, user, farm_id)
    updates = data.model_dump(exclude_unset=True)
    if "kato_code" in updates and updates["kato_code"]:
        if not db.get(models.Kato, updates["kato_code"]):
            raise HTTPException(400, "Выбран несуществующий регион КАТО")
    for k, v in updates.items():
        setattr(farm, k, v.strip() if isinstance(v, str) else v)

    # Автоматически обновляем kato_code у животных этого хозяйства, если регион сменился
    if "kato_code" in updates and updates["kato_code"]:
        animals = db.scalars(select(models.Animal).where(models.Animal.farm_id == farm.id)).all()
        for a in animals:
            a.kato_code = updates["kato_code"]

    db.commit()
    db.refresh(farm)
    out = schemas.FarmOut.model_validate(farm)
    out.region_name = _resolve_kato_full_name(db, farm.kato_code)
    return out


# ───── Места содержания (Загоны, пастбища) + подсказки для задач ─────
@router.get("/pens", response_model=list[schemas.PenOut])
def pens(
    farm_id: int | None = None,
    user: models.User = Depends(current_user),
    db: Session = Depends(get_db),
):
    P, F = models.Pen, models.Farm
    q = select(P, F.name).join(F, F.id == P.farm_id).where(F.id.in_(accessible_farm_ids(user)))
    if farm_id:
        q = q.where(P.farm_id == farm_id)

    result = []
    for p, f_name in db.execute(q.order_by(P.id)).all():
        cnt = db.scalar(
            select(func.count()).select_from(models.Animal)
            .where(models.Animal.pen_id == p.id, models.Animal.status == "ACTIVE")
        ) or 0
        out = schemas.PenOut.model_validate(p)
        out.farm_name = f_name
        out.animals_count = cnt
        result.append(out)
    return result


@router.post("/pens", response_model=schemas.PenOut, status_code=201)
def create_pen(
    data: schemas.PenCreate,
    user: models.User = Depends(current_user),
    db: Session = Depends(get_db),
):
    farm = _get_owned_farm(db, user, data.farm_id)
    pen = models.Pen(
        farm_id=farm.id,
        name=data.name.strip(),
        pen_type=data.pen_type,
        capacity=data.capacity,
    )
    db.add(pen)
    db.commit()
    db.refresh(pen)
    out = schemas.PenOut.model_validate(pen)
    out.farm_name = farm.name
    return out


@router.patch("/pens/{pen_id}", response_model=schemas.PenOut)
def update_pen(
    pen_id: int,
    data: schemas.PenUpdate,
    user: models.User = Depends(current_user),
    db: Session = Depends(get_db),
):
    pen = db.get(models.Pen, pen_id)
    if not pen:
        raise HTTPException(404, "Место содержания не найдено")
    farm = _get_owned_farm(db, user, pen.farm_id)
    for k, v in data.model_dump(exclude_unset=True).items():
        setattr(pen, k, v.strip() if isinstance(v, str) else v)
    db.commit()
    db.refresh(pen)
    out = schemas.PenOut.model_validate(pen)
    out.farm_name = farm.name
    return out


@router.delete("/pens/{pen_id}", status_code=204)
def delete_pen(
    pen_id: int,
    user: models.User = Depends(current_user),
    db: Session = Depends(get_db),
):
    pen = db.get(models.Pen, pen_id)
    if not pen:
        raise HTTPException(404, "Место содержания не найдено")
    _get_owned_farm(db, user, pen.farm_id)
    animals = db.scalars(select(models.Animal).where(models.Animal.pen_id == pen.id)).all()
    for a in animals:
        a.pen_id = None
    db.delete(pen)
    db.commit()


@router.get("/place-suggestions", response_model=list[schemas.PlaceSuggestionOut])
def place_suggestions(
    user: models.User = Depends(current_user),
    db: Session = Depends(get_db),
):
    """Готовые подсказки мест (загоны и пастбища) для поля 'Место' при создании задачи."""
    P, F = models.Pen, models.Farm
    q = select(P, F.name).join(F, F.id == P.farm_id).where(F.id.in_(accessible_farm_ids(user)))
    rows = db.execute(q.order_by(F.name, P.name)).all()
    return [
        schemas.PlaceSuggestionOut(
            label=f"{p.name} ({f_name})",
            pen_id=p.id,
            farm_id=p.farm_id,
            pen_type=p.pen_type,
        )
        for p, f_name in rows
    ]