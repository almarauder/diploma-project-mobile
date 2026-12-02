from datetime import datetime, timezone

from sqlalchemy import func, select

from app import models
from app.security import accessible_animal_ids, animals_filter

HEALTH_OK = {"healthy", "ok", "в порядке", "здоров"}
HEALTH_ATTENTION = {"needs_inspection", "needs_attention", "sick", "нужен осмотр", "болен"}


def farm_stats(db, user) -> dict:
    A, V = models.Animal, models.Vaccination
    now = datetime.now(timezone.utc)
    flt = animals_filter(user)
    ids = accessible_animal_ids(user)

    total = db.scalar(select(func.count()).select_from(A).where(flt))
    by_species = db.execute(
        select(models.Species.name_ru, func.count(A.id)).select_from(A)
        .outerjoin(models.Species, models.Species.id == A.species_id)
        .where(flt).group_by(models.Species.name_ru).order_by(func.count(A.id).desc())).all()
    by_status = db.execute(
        select(A.status, func.count(A.id)).where(flt).group_by(A.status)).all()

    ok = attention = other = 0
    for s, c in db.execute(select(A.health_status, func.count(A.id)).where(flt).group_by(A.health_status)):
        key = (s or "").strip().lower()
        if not key or key in HEALTH_OK:
            ok += c
        elif key in HEALTH_ATTENTION:
            attention += c
        else:
            other += c

    overdue = db.scalar(
        select(func.count()).select_from(V)
        .where(V.animal_id.in_(ids), V.status == "planned", V.planned_at < now))
    upcoming = db.execute(
        select(V.id, V.animal_id, V.vaccine_name, V.planned_at, A.inj_number,
               A.name.label("animal_name"))
        .select_from(V).join(A, A.id == V.animal_id)
        .where(V.animal_id.in_(ids), V.status == "planned", V.planned_at >= now)
        .order_by(V.planned_at).limit(5)).all()

    farm_name = db.scalar(select(models.Farm.name).where(models.Farm.owner_id == user.id)
                          .order_by(models.Farm.id).limit(1))
    state = db.get(models.SyncState, 1)

    return {
        "farm_name": farm_name,
        "animals_total": total,
        "by_species": [{"species": n or "Не указан", "count": c} for n, c in by_species],
        "by_status": [{"status": s or "Не указан", "count": c} for s, c in by_status],
        "health": {"ok": ok, "needs_inspection": attention, "other": other},
        "overdue_vaccinations": overdue,
        "upcoming_vaccinations": [
            {"id": r.id, "animal_id": r.animal_id, "inj_number": r.inj_number,
             "animal_name": r.animal_name, "vaccine_name": r.vaccine_name,
             "planned_at": r.planned_at} for r in upcoming],
        "last_sync_at": state.last_success_at if state else None,
    }