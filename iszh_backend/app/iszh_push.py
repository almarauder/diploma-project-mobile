import threading
import uuid
from datetime import datetime, timezone

from sqlalchemy import and_, or_, select

from app import models
from app.database import SessionLocal
from app.iszh_client import get_client

MAX_ATTEMPTS = 5
_lock = threading.Lock()


def _new_uuid(db, obj):
    """UUID выдаём заранее и сохраняем: если отправка оборвётся, повтор не создаст дубль в ИСЖ."""
    if not obj.iszh_id:
        obj.iszh_id = str(uuid.uuid4())
        db.commit()


def ensure_owner(db, client, user_id) -> str | None:
    if not user_id:
        return None
    u = db.get(models.User, user_id)
    if u is None:
        return None
    if not u.iszh_id:
        push_owner(db, client, u.id)
    return u.iszh_id


def ensure_animal(db, client, animal_id) -> str | None:
    a = db.get(models.Animal, animal_id)
    if a is None:
        return None
    if not a.iszh_id:
        push_animal(db, client, a.id)
    return a.iszh_id


def push_owner(db, client, user_id) -> str:
    u = db.get(models.User, user_id)
    if u is None:
        return "skipped"
    u.iszh_id = client.upsert_owner({
        "id": u.iszh_id or str(uuid.uuid4()), "iin_bin": u.iin_bin,
        "full_name": u.full_name, "phone": u.phone, "kato_code": u.kato_code,
    })
    return "ok"


def push_animal(db, client, animal_id) -> str:
    a = db.get(models.Animal, animal_id)
    if a is None or not a.inj_number:
        return "skipped"            # без номера ИНЖ в ИСЖ не регистрируем
    owner_uuid = ensure_owner(db, client, a.owner_id)
    kato = a.kato_code
    if not kato and a.owner_id:
        owner = db.get(models.User, a.owner_id)
        kato = owner.kato_code if owner else None
    a.iszh_id = client.upsert_animal({
        "id": a.iszh_id or str(uuid.uuid4()),
        "inj_number": a.inj_number, "rfid_chip": a.rfid_chip,
        "species_id": a.species_id, "breed_id": a.breed_id, "gender": a.gender,
        "birth_date": a.birth_date, "color_suit": a.color_suit,
        "owner_id": owner_uuid, "kato_code": kato, "status": a.status,
        "mother_inj": a.mother_inj, "identification_date": a.identification_date,
    })
    return "ok"


def push_movement(db, client, movement_id) -> str:
    m = db.get(models.Movement, movement_id)
    if m is None:
        return "skipped"
    animal_uuid = ensure_animal(db, client, m.animal_id)
    if not animal_uuid:
        return "waiting"            # животного ещё нет в ИСЖ
    from_uuid = ensure_owner(db, client, m.from_owner_id)
    to_uuid = ensure_owner(db, client, m.to_owner_id)
    _new_uuid(db, m)
    m.iszh_id = client.add_movement({
        "id": m.iszh_id, "animal_id": animal_uuid,
        "from_owner_id": from_uuid, "to_owner_id": to_uuid,
        "from_kato": m.from_kato, "to_kato": m.to_kato,
        "vet_certificate": m.vet_certificate, "movement_date": m.movement_date,
    })
    return "ok"


def push_vet_event(db, client, vaccination_id) -> str:
    v = db.get(models.Vaccination, vaccination_id)
    if v is None or v.status != "done":
        return "skipped"
    animal_uuid = ensure_animal(db, client, v.animal_id)
    if not animal_uuid:
        return "waiting"
    _new_uuid(db, v)
    v.iszh_id = client.add_vet_event({
        "id": v.iszh_id, "animal_id": animal_uuid, "event_type": "vaccination",
        "disease_name": v.vaccine_name, "drug_or_test": v.vaccine_name, "result": None,
        "event_date": (v.done_at or datetime.now(timezone.utc)).date(),
        "next_due_date": None, "certificate_num": v.certificate_num,
    })
    return "ok"


PUSHERS = {
    "owner": push_owner,
    "animal": push_animal,
    "movement": push_movement,
    "vet_event": push_vet_event,
}


def push_pending() -> dict:
    """Отправить в ИСЖ всё, что накопилось в очереди."""
    stats = {"ok": 0, "skipped": 0, "waiting": 0, "error": 0}
    with _lock:
        client = get_client()
        db = SessionLocal()
        try:
            Q = models.IszhOutbox
            ids = db.scalars(
                select(Q.id).where(or_(
                    Q.status.in_(["pending", "waiting"]),
                    and_(Q.status == "error", Q.attempts < MAX_ATTEMPTS),
                )).order_by(Q.id)
            ).all()

            for oid in ids:
                ob = db.get(Q, oid)
                try:
                    result = PUSHERS[ob.entity](db, client, ob.entity_id)
                    ob.status = "done" if result == "ok" else result
                    ob.last_error = None
                    if result == "ok":
                        ob.done_at = datetime.now(timezone.utc)
                    db.commit()
                except Exception as e:
                    db.rollback()
                    ob = db.get(Q, oid)
                    ob.status = "error"
                    ob.attempts += 1
                    ob.last_error = str(e)[:1000]
                    db.commit()
                    result = "error"
                stats[result] += 1
        finally:
            db.close()
    return stats