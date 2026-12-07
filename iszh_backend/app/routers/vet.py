import re
from datetime import date, datetime, timedelta, timezone

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app import models, schemas
from app.database import get_db
from app.routers.notifications import push_notification
from app.security import (
    accessible_animal_ids,
    animals_filter,
    current_user,
    get_animal_for,
    is_state_vet,
    is_vet,
)

router = APIRouter(prefix="/vet", tags=["vet"])


def _commit(db: Session):
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(409, "Неверная ссылка (животное или пользователь не найдены)")


def _vet_only(user: models.User, what: str):
    if not is_vet(user):
        raise HTTPException(403, f"{what} может только ветеринар")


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
    if user.role not in ("owner", "vet", "qa_admin"):
        raise HTTPException(403, "Планировать и проводить вакцинацию может владелец или ветеринар")

    get_animal_for(db, user, data.animal_id)
    payload = data.model_dump(exclude_none=True)

    if payload.get("status") == "done" or payload.get("done_at"):
        _vet_only(user, "Отметить вакцинацию выполненной")
    if payload.get("certificate_num") and not is_state_vet(user):
        raise HTTPException(403, "Присваивать официальный номер ветсертификата может только госветврач")

    if is_vet(user):
        payload.setdefault("vet_id", user.id)
    row = models.Vaccination(**payload)
    db.add(row)
    _commit(db)
    db.refresh(row)
    return row


@router.patch("/vaccinations/{vac_id}", response_model=schemas.VaccinationOut)
def update_vaccination(vac_id: int, data: schemas.VaccinationUpdate,
                       user: models.User = Depends(current_user), db: Session = Depends(get_db)):
    if user.role not in ("owner", "vet", "qa_admin"):
        raise HTTPException(403, "Изменять запись о вакцинации может владелец или ветеринар")

    row = _vaccination_for(db, user, vac_id)
    updates = data.model_dump(exclude_unset=True)

    if updates.get("status") == "done" or "done_at" in updates:
        _vet_only(user, "Отметить вакцинацию выполненной")
    if "certificate_num" in updates and updates["certificate_num"] and not is_state_vet(user):
        raise HTTPException(403, "Присваивать официальный номер ветсертификата может только госветврач")

    for k, v in updates.items():
        setattr(row, k, v)
    _commit(db)
    db.refresh(row)
    return row


@router.post("/vaccinations/{vac_id}/done", response_model=schemas.VaccinationOut)
def mark_vaccination_done(vac_id: int, user: models.User = Depends(current_user),
                          db: Session = Depends(get_db)):
    _vet_only(user, "Отметить вакцинацию выполненной")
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
    _vet_only(user, "Создавать ветеринарные осмотры")
    get_animal_for(db, user, data.animal_id)
    payload = data.model_dump(exclude_none=True)
    payload["inspector_id"] = user.id
    row = models.Inspection(**payload)
    db.add(row)
    _commit(db)
    db.refresh(row)
    return row


# ───── обход стада (Herd Rounds) ─────
def _age_label(birth_date: date | None) -> str | None:
    if not birth_date:
        return None
    days = (date.today() - birth_date).days
    if days < 0:
        return None
    months = days // 30
    if months < 12:
        return f"{max(1, months)} мес."
    years = days // 365
    return f"{years} г." if years < 5 else f"{years} лет"


def _build_round_summary(db: Session, user: models.User, r: models.HerdRound) -> schemas.RoundSummaryOut:
    A, S = models.Animal, models.Species
    q = select(A, S.name_ru).outerjoin(S, S.id == A.species_id).where(
        animals_filter(user), A.status == "ACTIVE"
    )
    if r.farm_id:
        q = q.where(A.farm_id == r.farm_id)
    herd_rows = db.execute(q.order_by(A.id)).all()

    items_by_animal = {
        it.animal_id: it
        for it in db.scalars(select(models.HerdRoundItem).where(models.HerdRoundItem.round_id == r.id)).all()
    }

    checklist: list[schemas.RoundAnimalItemOut] = []
    scanned_list: list[schemas.RoundAnimalItemOut] = []
    ok_cnt = 0
    insp_cnt = 0

    for a, sp_name in herd_rows:
        it = items_by_animal.get(a.id)
        st = it.status if it else "pending"
        if st == "ok":
            ok_cnt += 1
        elif st == "needs_inspection":
            insp_cnt += 1

        item_out = schemas.RoundAnimalItemOut(
            animal_id=a.id,
            name=a.name,
            tag_number=a.tag_number,
            inj_number=a.inj_number,
            species_name=sp_name,
            age_label=_age_label(a.birth_date),
            round_status=st,
            note=it.note if it else None,
            scanned_at=it.scanned_at if it else None,
        )
        checklist.append(item_out)
        if it:
            scanned_list.append(item_out)

    total = max(r.total_target, len(herd_rows))
    checked = ok_cnt + insp_cnt
    remaining = max(0, total - checked)
    progress = round((checked / total) * 100) if total > 0 else 0
    scanned_list.sort(key=lambda x: x.scanned_at or r.started_at, reverse=True)

    return schemas.RoundSummaryOut(
        id=r.id,
        farm_id=r.farm_id,
        status=r.status,
        total_target=total,
        checked_count=checked,
        ok_count=ok_cnt,
        needs_inspection_count=insp_cnt,
        remaining_count=remaining,
        progress_percent=progress,
        started_at=r.started_at,
        finished_at=r.finished_at,
        recent_items=scanned_list[:10],
        checklist=checklist,
    )


def _require_round_role(user: models.User):
    if user.role not in ("owner", "worker", "qa_admin"):
        raise HTTPException(403, "Проводить обход стада может только владелец или работник хозяйства")


@router.get("/rounds/active", response_model=schemas.RoundSummaryOut | None)
def get_active_round(user: models.User = Depends(current_user), db: Session = Depends(get_db)):
    _require_round_role(user)
    r = db.scalar(
        select(models.HerdRound)
        .where(models.HerdRound.user_id == user.id, models.HerdRound.status == "active")
        .order_by(models.HerdRound.id.desc())
        .limit(1)
    )
    if not r:
        return None
    return _build_round_summary(db, user, r)


@router.post("/rounds", response_model=schemas.RoundSummaryOut, status_code=201)
def start_round(
    data: schemas.RoundStartIn,
    user: models.User = Depends(current_user),
    db: Session = Depends(get_db),
):
    _require_round_role(user)
    existing = db.scalar(
        select(models.HerdRound)
        .where(models.HerdRound.user_id == user.id, models.HerdRound.status == "active")
        .order_by(models.HerdRound.id.desc())
        .limit(1)
    )
    if existing:
        return _build_round_summary(db, user, existing)

    q = select(models.Animal).where(animals_filter(user), models.Animal.status == "ACTIVE")
    if data.farm_id:
        q = q.where(models.Animal.farm_id == data.farm_id)
    total = len(db.scalars(q).all())

    r = models.HerdRound(user_id=user.id, farm_id=data.farm_id, total_target=total)
    db.add(r)
    db.commit()
    db.refresh(r)
    return _build_round_summary(db, user, r)


@router.post("/rounds/{round_id}/scan", response_model=schemas.RoundSummaryOut)
def scan_in_round(
    round_id: int,
    data: schemas.RoundScanIn,
    user: models.User = Depends(current_user),
    db: Session = Depends(get_db),
):
    _require_round_role(user)
    r = db.get(models.HerdRound, round_id)
    if not r or r.user_id != user.id:
        raise HTTPException(404, "Сессия обхода не найдена")
    if r.status != "active":
        raise HTTPException(400, "Этот обход уже завершён")

    animal = None
    if data.animal_id:
        animal = get_animal_for(db, user, data.animal_id)
    elif data.tag_code:
        clean_code = re.sub(r"\s+", "", data.tag_code).upper()
        A = models.Animal
        animal = db.scalar(select(A).where(
            (A.rfid_chip == clean_code) | (A.inj_number == clean_code) | (A.tag_number == clean_code),
            animals_filter(user),
        ))
    if not animal:
        raise HTTPException(404, "Животное с такой биркой не найдено")

    now = datetime.now(timezone.utc)
    item = db.scalar(
        select(models.HerdRoundItem).where(
            models.HerdRoundItem.round_id == r.id,
            models.HerdRoundItem.animal_id == animal.id,
        )
    )
    if item:
        item.status = data.status
        item.note = data.note
        item.scanned_at = now
    else:
        db.add(models.HerdRoundItem(
            round_id=r.id,
            animal_id=animal.id,
            status=data.status,
            note=data.note,
            scanned_at=now,
        ))

    # Обновляем статус здоровья; если сканировал работник — ставим задачу и уведомление владельцу фермы
    tag = animal.inj_number or animal.tag_number or f"ID {animal.id}"
    notify_user_id = animal.owner_id or user.id
    if data.status == "needs_inspection":
        animal.health_status = "NEEDS_INSPECTION"
        db.add(models.Task(
            user_id=notify_user_id,
            animal_id=animal.id,
            kind="inspection",
            title=f"Осмотр после обхода: {animal.name or tag}",
            note=data.note or f"Отмечено при обходе ({user.full_name})",
            due_at=now + timedelta(hours=4),
        ))
        push_notification(
            db,
            user_id=notify_user_id,
            kind="inspection",
            title="Животному нужен осмотр",
            body=f"{animal.name or 'Животное'} · Бирка №{tag}",
            animal_id=animal.id,
            dedupe_key=f"round-insp-{r.id}-{animal.id}",
        )
    else:
        if animal.health_status == "NEEDS_INSPECTION":
            animal.health_status = "HEALTHY"

    db.commit()
    db.refresh(r)
    return _build_round_summary(db, user, r)


@router.post("/rounds/{round_id}/finish", response_model=schemas.RoundSummaryOut)
def finish_round(
    round_id: int,
    user: models.User = Depends(current_user),
    db: Session = Depends(get_db),
):
    _require_round_role(user)
    r = db.get(models.HerdRound, round_id)
    if not r or r.user_id != user.id:
        raise HTTPException(404, "Сессия обхода не найдена")
    if r.status == "active":
        r.status = "finished"
        r.finished_at = datetime.now(timezone.utc)
        summary = _build_round_summary(db, user, r)
        push_notification(
            db,
            user_id=user.id,
            kind="round_done",
            title="Обход стада завершён",
            body=f"Проверено {summary.checked_count} из {summary.total_target} · нужен осмотр: {summary.needs_inspection_count}",
            dedupe_key=f"round-done-{r.id}",
        )
        db.commit()
        db.refresh(r)
    return _build_round_summary(db, user, r)