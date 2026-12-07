from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy import func, or_, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session
from app.routers.notifications import push_notification
from datetime import date, datetime, timedelta, timezone

from app import models, schemas
from app.database import get_db
from app.security import animals_filter, current_user, get_animal_for, is_staff

router = APIRouter(prefix="/animals", tags=["animals"])

def _calc_weight_stats(weights: list[models.WeightHistory]):
    if not weights:
        return None, None, None, None
    ordered = sorted(weights, key=lambda w: w.measured_at)
    cur = ordered[-1].weight_kg
    prev = ordered[-2].weight_kg if len(ordered) >= 2 else None
    delta_kg = round(cur - prev, 2) if prev is not None else None
    delta_pct = round(((cur - prev) / prev) * 100, 1) if prev and prev > 0 else None
    return cur, prev, delta_kg, delta_pct

def _check_placement(db: Session, user: models.User, farm_id, pen_id):
    """Проверка прав на размещение животного в хозяйстве и загоне."""
    if is_staff(user):  # qa_admin может всё
        return
    if user.role == "worker":
        fm = db.scalar(
            select(models.FarmMember).where(
                models.FarmMember.user_id == user.id,
                models.FarmMember.farm_id == farm_id,
                models.FarmMember.status == "active",
            )
        ) if farm_id else None
        if not fm:
            raise HTTPException(403, "Вы не прикреплены к этому хозяйству")
        if fm.pen_id and pen_id and fm.pen_id != pen_id:
            raise HTTPException(403, "Вы можете работать только в своём загоне")
        return

    if farm_id:
        farm = db.get(models.Farm, farm_id)
        if not farm or farm.owner_id != user.id:
            raise HTTPException(403, "Нельзя использовать чужое хозяйство")
    if pen_id:
        pen = db.get(models.Pen, pen_id)
        farm = db.get(models.Farm, pen.farm_id) if pen else None
        if not farm or farm.owner_id != user.id:
            raise HTTPException(403, "Нельзя использовать чужой загон")

@router.get("", response_model=list[schemas.AnimalOut])
def list_animals(
    search: str | None = None,
    species_id: int | None = None,
    gender: str | None = None,
    age_group: str | None = Query(None, pattern="^(lt1|1to3|gt3)$"),
    health_status: str | None = None,
    has_planned_vaccination: bool | None = None,
    farm_id: int | None = None,
    pen_id: int | None = None,
    status: str = "ACTIVE",
    limit: int = Query(50,ge=1, le=1000),
    offset: int = 0,
    user: models.User = Depends(current_user),
    db: Session = Depends(get_db),
):
    A, V = models.Animal, models.Vaccination
    q = select(A).where(animals_filter(user))
    if status != "ALL":
        q = q.where(A.status == status)
    if species_id:
        q = q.where(A.species_id == species_id)
    if gender:
        q = q.where(A.gender == gender.upper())
    if health_status:
        q = q.where(A.health_status == health_status.upper())
    if farm_id:
        q = q.where(A.farm_id == farm_id)
    if pen_id:
        q = q.where(A.pen_id == pen_id)

    # Фильтр по возрасту: До 1 года | 1-3 года | Старше 3 лет
    today = date.today()
    if age_group == "lt1":
        q = q.where(A.birth_date >= today - timedelta(days=365))
    elif age_group == "1to3":
        q = q.where(A.birth_date < today - timedelta(days=365), A.birth_date >= today - timedelta(days=365 * 3))
    elif age_group == "gt3":
        q = q.where(A.birth_date < today - timedelta(days=365 * 3))

    # Фильтр по наличию/отсутствию запланированной вакцинации
    if has_planned_vaccination is not None:
        planned_subq = select(V.animal_id).where(func.lower(V.status) == "planned")
        q = q.where(A.id.in_(planned_subq) if has_planned_vaccination else ~A.id.in_(planned_subq))

    if search:
        s = f"%{search.strip()}%"
        q = q.where(
            or_(A.tag_number.ilike(s), A.inj_number.ilike(s), A.rfid_chip.ilike(s), A.name.ilike(s))
        )
    return db.scalars(q.order_by(A.id.desc()).offset(offset).limit(limit)).all()

@router.get("/counts")
def animal_counts(
    farm_id: int | None = None,
    user: models.User = Depends(current_user),
    db: Session = Depends(get_db),
):
    """Счётчики по видам и здоровью для чипсов на экране «Животные» и «Фильтры»."""
    A, S = models.Animal, models.Species
    base_q = select(A).where(animals_filter(user), A.status == "ACTIVE")
    if farm_id:
        base_q = base_q.where(A.farm_id == farm_id)
    animals = db.scalars(base_q).all()

    species_names = dict(db.execute(select(S.id, S.name_ru)).all())
    by_species: dict[int, int] = {}
    healthy = sick = needs_insp = 0
    for a in animals:
        if a.species_id:
            by_species[a.species_id] = by_species.get(a.species_id, 0) + 1
        st = (a.health_status or "HEALTHY").upper()
        if st == "HEALTHY":
            healthy += 1
        elif st == "SICK":
            sick += 1
        elif st == "NEEDS_INSPECTION":
            needs_insp += 1

    # Сколько животных ждут плановой вакцинации
    animal_ids = [a.id for a in animals]
    planned_vac_animals = (
            db.scalar(
                select(func.count(func.distinct(models.Vaccination.animal_id))).where(
                    models.Vaccination.animal_id.in_(animal_ids),
                    func.lower(models.Vaccination.status) == "planned",
                )
            )
            or 0
    ) if animal_ids else 0

    return {
        "total": len(animals),
        "healthy": healthy,
        "sick": sick,
        "needs_inspection": needs_insp,
        "needs_vaccination": planned_vac_animals,
        "by_species": [
            {"species_id": sid, "species_name": species_names.get(sid, "Прочие"), "count": cnt}
            for sid, cnt in sorted(by_species.items(), key=lambda x: x[1], reverse=True)
        ],
    }

# Скан бирки (вкладка «Штрихкод»): RFID, ИНЖ или номер бирки
@router.get("/by-tag/{code}", response_model=schemas.AnimalOut)
def get_by_tag(code: str, user: models.User = Depends(current_user), db: Session = Depends(get_db)):
    A = models.Animal
    animal = db.scalar(select(A).where(
        or_(A.rfid_chip == code, A.inj_number == code, A.tag_number == code),
        animals_filter(user)))
    if not animal:
        raise HTTPException(404, "Бирка не найдена")
    return animal


# Полная карточка: данные ИСЖ + наша информация
@router.get("/{animal_id}/card", response_model=schemas.AnimalCard)
def animal_card(animal_id: int, user: models.User = Depends(current_user),
                db: Session = Depends(get_db)):
    a = get_animal_for(db, user, animal_id)
    card = schemas.AnimalCard.model_validate(a)

    if a.species_id:
        card.species_name = db.scalar(select(models.Species.name_ru).where(models.Species.id == a.species_id))
    if a.breed_id:
        card.breed_name = db.scalar(select(models.Breed.name_ru).where(models.Breed.id == a.breed_id))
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
    cur, _, d_kg, d_pct = _calc_weight_stats(a.weights)
    card.last_weight_kg = cur
    card.weight_delta_kg = d_kg
    card.weight_delta_percent = d_pct
    card.movements.sort(key=lambda m: m.movement_date, reverse=True)

    # Последний обход стада для блока «Здоровье»
    last_round_item = db.scalar(
        select(models.HerdRoundItem)
        .where(models.HerdRoundItem.animal_id == animal_id)
        .order_by(models.HerdRoundItem.scanned_at.desc())
        .limit(1)
    )
    if last_round_item:
        card.last_round_checked_at = last_round_item.scanned_at
        card.last_round_status = last_round_item.status

    # Ближайшая запланированная вакцинация и ФИО ветеринара
    next_vac = db.scalar(
        select(models.Vaccination)
        .where(models.Vaccination.animal_id == animal_id, models.Vaccination.status == "planned")
        .order_by(models.Vaccination.planned_at.asc().nulls_last())
        .limit(1)
    )
    if next_vac:
        card.next_vaccination = schemas.VaccinationOut.model_validate(next_vac)
        if next_vac.vet_id:
            vet = db.get(models.User, next_vac.vet_id)
            card.next_vaccination_vet_name = vet.full_name if vet else None

    gps = db.scalar(select(models.Telemetry).where(models.Telemetry.animal_id == animal_id)
                    .order_by(models.Telemetry.recorded_at.desc()).limit(1))
    card.last_gps = schemas.TelemetryOut.model_validate(gps) if gps else None
    return card


@router.get("/{animal_id}", response_model=schemas.AnimalOut)
def get_animal(animal_id: int, user: models.User = Depends(current_user), db: Session = Depends(get_db)):
    return get_animal_for(db, user, animal_id)


def _raise_animal_integrity_error(err: IntegrityError):
    msg = str(err.orig).lower()
    if "inj_number" in msg:
        raise HTTPException(409, "Животное с таким номером ИНЖ уже существует")
    if "rfid_chip" in msg:
        raise HTTPException(409, "Животное с таким RFID-чипом уже существует")
    if "species_id" in msg:
        raise HTTPException(409, "Указан несуществующий вид животного (species_id)")
    if "breed_id" in msg:
        raise HTTPException(409, "Указана несуществующая порода (breed_id)")
    if "kato_code" in msg:
        raise HTTPException(409, "Указан неверный код КАТО (kato_code)")
    if "farm_id" in msg or "pen_id" in msg:
        raise HTTPException(409, "Указано несуществующее хозяйство или загон")
    raise HTTPException(409, f"Ошибка целостности данных: {err.orig}")


@router.post("", response_model=schemas.AnimalOut, status_code=201)
def create_animal(data: schemas.AnimalCreate, user: models.User = Depends(current_user),
                  db: Session = Depends(get_db)):
    if user.role not in ("owner", "worker", "qa_admin"):
        raise HTTPException(403, "Добавлять животных может только владелец или работник хозяйства")

    payload = data.model_dump(exclude_none=True)
    initial_weight = payload.pop("weight_kg", None)

    # 1. Синхронизация tag_number <-> inj_number
    if payload.get("tag_number") and not payload.get("inj_number"):
        payload["inj_number"] = payload["tag_number"]
    elif payload.get("inj_number") and not payload.get("tag_number"):
        payload["tag_number"] = payload["inj_number"]

    # 2. Автоподстановка хозяйства (если указан pen_id -> берём его farm_id)
    if payload.get("pen_id") and not payload.get("farm_id"):
        pen = db.get(models.Pen, payload["pen_id"])
        if pen:
            payload["farm_id"] = pen.farm_id

    # 3. Определение владельца (owner_id) и фермы в зависимости от роли
    if user.role == "worker":
        # Работник не может стать владельцем — ищем ферму, куда он назначен
        q_fm = select(models.FarmMember).where(
            models.FarmMember.user_id == user.id,
            models.FarmMember.member_role == "worker",
            models.FarmMember.status == "active",
        )
        if payload.get("farm_id"):
            q_fm = q_fm.where(models.FarmMember.farm_id == payload["farm_id"])
        memberships = db.scalars(q_fm).all()
        if not memberships:
            raise HTTPException(403, "Вы не прикреплены ни к одному хозяйству")
        if len(memberships) > 1 and not payload.get("farm_id"):
            raise HTTPException(400, "Укажите farm_id, так как вы работаете в нескольких хозяйствах")

        fm = memberships[0]
        if fm.pen_id and payload.get("pen_id") and payload["pen_id"] != fm.pen_id:
            raise HTTPException(403, "Вы закреплены за другим загоном")
        if fm.pen_id and not payload.get("pen_id"):
            payload["pen_id"] = fm.pen_id

        farm = db.get(models.Farm, fm.farm_id)
        payload["farm_id"] = farm.id
        payload["owner_id"] = farm.owner_id  # Юридический владелец — хозяин фермы!

    elif user.role == "owner":
        payload["owner_id"] = user.id
        if not payload.get("farm_id"):
            user_farms = db.scalars(select(models.Farm).where(models.Farm.owner_id == user.id)).all()
            if len(user_farms) == 1:
                payload["farm_id"] = user_farms[0].id

    else:  # qa_admin (тестировщик Серик)
        payload.setdefault("owner_id", user.id)
        if not payload.get("farm_id"):
            user_farms = db.scalars(select(models.Farm).where(models.Farm.owner_id == payload["owner_id"])).all()
            if len(user_farms) == 1:
                payload["farm_id"] = user_farms[0].id

    _check_placement(db, user, payload.get("farm_id"), payload.get("pen_id"))

    # 4. Автоподстановка КАТО: сначала из хозяйства, если нет — из профиля пользователя
    if not payload.get("kato_code"):
        if payload.get("farm_id"):
            farm = db.get(models.Farm, payload["farm_id"])
            if farm and farm.kato_code:
                payload["kato_code"] = farm.kato_code
        if not payload.get("kato_code") and user.kato_code:
            payload["kato_code"] = user.kato_code

    # 5. Автоподстановка даты идентификации для ИСЖ
    payload.setdefault("identification_date", date.today())

    animal = models.Animal(**payload)
    db.add(animal)
    try:
        db.flush()
        if not animal.inj_number:
            auto_code = f"KZA{animal.id:09d}"
            animal.inj_number = auto_code
            animal.tag_number = animal.tag_number or auto_code

        if initial_weight is not None:
            db.add(models.WeightHistory(
                animal_id=animal.id,
                weight_kg=initial_weight,
                method="manual",
                note="Начальный вес при регистрации",
            ))

        tag = animal.inj_number or animal.tag_number or f"ID {animal.id}"
        parts = [f"Бирка №{tag}"]
        if animal.species_id:
            sp = db.get(models.Species, animal.species_id)
            if sp:
                parts.append(sp.name_ru)
        if animal.pen_id:
            pen = db.get(models.Pen, animal.pen_id)
            if pen:
                parts.append(pen.name)
        if user.role == "worker":
            parts.append(f"добавил работник {user.full_name}")

        push_notification(
            db,
            user_id=animal.owner_id,
            kind="animal_added",
            title="Новое животное добавлено",
            body=" · ".join(parts),
            animal_id=animal.id,
            dedupe_key=f"animal-added-{animal.id}",
        )

        if animal.mother_inj:
            push_notification(
                db,
                user_id=animal.owner_id,
                kind="calving",
                title="Зарегистрирован отёл",
                body=f"Мать №{animal.mother_inj} · проверьте бирку телёнка",
                animal_id=animal.id,
                dedupe_key=f"calving-{animal.id}",
            )

        if animal.health_status == "SICK":
            push_notification(
                db,
                user_id=animal.owner_id,
                kind="inspection",
                title="Животному нужен осмотр",
                body=f"Бирка №{tag} · статус: Болен",
                animal_id=animal.id,
                dedupe_key=f"sick-create-{animal.id}",
            )

        db.commit()
    except IntegrityError as e:
        db.rollback()
        _raise_animal_integrity_error(e)
    db.refresh(animal)
    return animal

@router.patch("/{animal_id}", response_model=schemas.AnimalOut)
def update_animal(animal_id: int, data: schemas.AnimalUpdate,
                  user: models.User = Depends(current_user), db: Session = Depends(get_db)):
    if user.role not in ("owner", "worker", "vet", "qa_admin"):
        raise HTTPException(403, "У вас нет прав на редактирование карточки животного")

    animal = get_animal_for(db, user, animal_id)
    updates = data.model_dump(exclude_unset=True)
    new_weight = updates.pop("weight_kg", None)

    # Ограничение редактируемых полей в зависимости от роли
    if user.role == "vet":
        allowed = {"health_status", "notes"}
        forbidden = set(updates.keys()) - allowed
        if forbidden:
            raise HTTPException(403, "Ветеринар может изменять только статус здоровья, вес и заметки")
    elif user.role == "worker":
        allowed = {"health_status", "pen_id", "notes", "photo_url"}
        forbidden = set(updates.keys()) - allowed
        if forbidden:
            raise HTTPException(403, "Работник может изменять только статус здоровья, загон, фото и заметки")
    elif user.role == "owner":
        updates.pop("owner_id", None)  # смена владельца только через перемещение

    # Если работник или владелец меняет загон — проверяем доступ и подставляем farm_id
    if updates.get("pen_id"):
        pen = db.get(models.Pen, updates["pen_id"])
        if not pen:
            raise HTTPException(404, "Указанный загон не найден")
        if user.role == "worker" and pen.farm_id != animal.farm_id:
            raise HTTPException(403, "Работник не может переводить животное в другое хозяйство")
        if "farm_id" not in updates:
            updates["farm_id"] = pen.farm_id

    if "farm_id" in updates or "pen_id" in updates:
        _check_placement(db, user, updates.get("farm_id", animal.farm_id), updates.get("pen_id"))

    # Защита и синхронизация бирки / ИНЖ
    if animal.iszh_id:
        updates.pop("inj_number", None)        # номер ИНЖ уже зарегистрирован в ИСЖ, менять нельзя
    else:
        if "tag_number" in updates and updates["tag_number"] and "inj_number" not in updates:
            updates["inj_number"] = updates["tag_number"]
        elif "inj_number" in updates and updates["inj_number"] and "tag_number" not in updates:
            updates["tag_number"] = updates["inj_number"]

    # Если животное перевели в другое хозяйство и явно не указали новый КАТО — берём КАТО хозяйства
    if updates.get("farm_id") and "kato_code" not in updates:
        farm = db.get(models.Farm, updates["farm_id"])
        if farm and farm.kato_code:
            updates["kato_code"] = farm.kato_code

    for key, value in updates.items():
        setattr(animal, key, value)

    # Если при редактировании передали вес — записываем в историю взвешиваний
    if new_weight is not None:
        db.add(models.WeightHistory(
            animal_id=animal.id,
            weight_kg=new_weight,
            method="manual",
            note="Обновлено при редактировании карточки",
        ))

    if updates.get("health_status") == "SICK":
        tag = animal.inj_number or animal.tag_number or f"ID {animal.id}"
        push_notification(
            db,
            user_id=animal.owner_id,
            kind="inspection",
            title="Животному нужен осмотр",
            body=f"Бирка №{tag} · статус изменён на Болен",
            animal_id=animal.id,
            dedupe_key=f"sick-upd-{animal.id}-{int(datetime.now(timezone.utc).timestamp())}",
        )

    try:
        db.commit()
    except IntegrityError as e:
        db.rollback()
        _raise_animal_integrity_error(e)
    db.refresh(animal)
    return animal


@router.delete("/{animal_id}", status_code=204)
def delete_animal(animal_id: int, user: models.User = Depends(current_user),
                  db: Session = Depends(get_db)):
    if user.role != "admin, qa_admin":
        raise HTTPException(403, "Удалять животных может только администратор")
    animal = get_animal_for(db, user, animal_id)
    db.delete(animal)
    db.commit()


# ───── вес ─────
@router.get("/{animal_id}/weights", response_model=list[schemas.WeightOut])
def list_weights(animal_id: int, user: models.User = Depends(current_user), db: Session = Depends(get_db)):
    get_animal_for(db, user, animal_id)
    W = models.WeightHistory
    return db.scalars(select(W).where(W.animal_id == animal_id).order_by(W.measured_at)).all()

@router.get("/{animal_id}/weights/analytics", response_model=schemas.WeightAnalyticsOut)
def weights_analytics(
    animal_id: int,
    period: str = Query("all", pattern="^(all|4m|6m|1y)$"),
    user: models.User = Depends(current_user),
    db: Session = Depends(get_db),
):
    get_animal_for(db, user, animal_id)
    W = models.WeightHistory
    q = select(W).where(W.animal_id == animal_id)
    now = datetime.now(timezone.utc).replace(tzinfo=None)
    if period == "4m":
        q = q.where(W.measured_at >= now - timedelta(days=120))
    elif period == "6m":
        q = q.where(W.measured_at >= now - timedelta(days=180))
    elif period == "1y":
        q = q.where(W.measured_at >= now - timedelta(days=365))

    rows = db.scalars(q.order_by(W.measured_at.asc())).all()
    cur, prev, d_kg, d_pct = _calc_weight_stats(rows)
    return schemas.WeightAnalyticsOut(
        current_weight=cur,
        previous_weight=prev,
        delta_kg=d_kg,
        delta_percent=d_pct,
        records_count=len(rows),
        history=[schemas.WeightOut.model_validate(r) for r in rows],
    )

@router.post("/{animal_id}/weights", response_model=schemas.WeightOut, status_code=201)
def add_weight(animal_id: int, data: schemas.WeightCreate,
               user: models.User = Depends(current_user), db: Session = Depends(get_db)):
    get_animal_for(db, user, animal_id)
    row = models.WeightHistory(animal_id=animal_id, **data.model_dump(exclude_none=True))
    db.add(row)
    db.commit()
    db.refresh(row)
    return row


# ───── перемещения ─────
@router.get("/{animal_id}/movements", response_model=list[schemas.MovementOut])
def list_movements(animal_id: int, user: models.User = Depends(current_user), db: Session = Depends(get_db)):
    get_animal_for(db, user, animal_id)
    Mv = models.Movement
    return db.scalars(select(Mv).where(Mv.animal_id == animal_id).order_by(Mv.movement_date.desc())).all()


@router.post("/{animal_id}/movements", response_model=schemas.MovementOut, status_code=201)
def add_movement(animal_id: int, data: schemas.MovementCreate,
                 user: models.User = Depends(current_user), db: Session = Depends(get_db)):
    if user.role not in ("owner", "qa_admin"):
        raise HTTPException(403, "Оформлять перемещение и смену владельца может только владелец")

    animal = get_animal_for(db, user, animal_id)
    payload = data.model_dump(exclude_none=True)

    if is_staff(user):
        payload.setdefault("from_owner_id", animal.owner_id)
    else:
        payload["from_owner_id"] = animal.owner_id  # «от кого» нельзя подделать

    payload.setdefault("from_kato", animal.kato_code)

    # При межрайонном перемещении проверяем наличие ветсправки (кроме qa_admin для свободного теста)
    if (
        user.role != "qa_admin"
        and payload.get("to_kato")
        and payload.get("from_kato")
        and payload["to_kato"] != payload["from_kato"]
        and not payload.get("vet_certificate")
    ):
        raise HTTPException(400, "Для перемещения в другой округ КАТО требуется номер ветсправки (vet_certificate)")

    mv = models.Movement(animal_id=animal_id, **payload)
    db.add(mv)

    # Если сменился владелец — переводим животное на него и отвязываем от старой фермы/загона
    if data.to_owner_id and data.to_owner_id != animal.owner_id:
        new_owner = db.get(models.User, data.to_owner_id)
        if not new_owner:
            raise HTTPException(404, "Новый владелец не найден")
        animal.owner_id = data.to_owner_id
        animal.pen_id = None
        new_farms = db.scalars(select(models.Farm).where(models.Farm.owner_id == data.to_owner_id)).all()
        animal.farm_id = new_farms[0].id if len(new_farms) == 1 else None

    if data.to_kato:
        animal.kato_code = data.to_kato

    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(409, "Неверный владелец или код КАТО")
    db.refresh(mv)
    return mv