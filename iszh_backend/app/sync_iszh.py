"""
Синхронизация с ИСЖ (схема iszh).
  push_pending()  наши изменения → ИСЖ   (app/iszh_push.py)
  run_sync()      данные ИСЖ → наша БД   (этот файл)
  full_sync()     push, затем pull, и запись состояния для экрана «Данные синхронизированы»
"""
import re
from datetime import datetime, timezone

from sqlalchemy import create_engine, func, text
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.exc import IntegrityError

from app import models
from app.config import settings
from app.database import SessionLocal
from app.iszh_push import push_pending


def read(src, sql: str) -> list[dict]:
    with src.connect() as conn:
        return [dict(r) for r in conn.execute(text(sql)).mappings()]


def phone_key(value) -> str:
    return re.sub(r"\D", "", value or "")[-10:]


def upsert(db, model, rows: list[dict], conflict: list[str], update: list[str],
           keep=(), soft=()) -> int:
    """update: перезаписать; keep: оставить наше, если уже заполнено; soft: взять новое, только если оно не пустое."""
    if not rows:
        return 0
    table = model.__table__
    for i in range(0, len(rows), 1000):
        stmt = pg_insert(table).values(rows[i:i + 1000])
        set_ = {c: stmt.excluded[c] for c in update}
        for c in keep:
            set_[c] = func.coalesce(table.c[c], stmt.excluded[c])
        for c in soft:
            set_[c] = func.coalesce(stmt.excluded[c], table.c[c])
        db.execute(stmt.on_conflict_do_update(index_elements=conflict, set_=set_))
    return len(rows)


def s(x):
    return str(x) if x is not None else None


def id_map(db, table: str) -> dict[str, int]:
    rows = db.execute(text(f"SELECT iszh_id, id FROM {table} WHERE iszh_id IS NOT NULL"))
    return {str(r[0]): r[1] for r in rows}


def run_sync() -> dict:
    if not settings.SOURCE_DATABASE_URL:
        raise RuntimeError("SOURCE_DATABASE_URL не задан")

    src = create_engine(settings.SOURCE_DATABASE_URL, pool_pre_ping=True)
    db = SessionLocal()
    stats = {}
    try:
        # 1. КАТО (самоссылка: сначала без parent_code, потом с ним)
        kato = read(src, "SELECT code, name_ru, parent_code FROM iszh.kato")
        upsert(db, models.Kato, [{**k, "parent_code": None} for k in kato], ["code"], ["name_ru"])
        stats["kato"] = upsert(db, models.Kato, kato, ["code"], ["name_ru", "parent_code"])

        # 2. Виды и породы
        species = read(src, "SELECT id, code, name_ru FROM iszh.species")
        stats["species"] = upsert(db, models.Species, species, ["id"], ["code", "name_ru"])
        breeds = read(src, "SELECT id, species_id, name_ru FROM iszh.breeds")
        stats["breeds"] = upsert(db, models.Breed, breeds, ["id"], ["species_id", "name_ru"])

        # 3. Владельцы → users.
        owners = read(src, "SELECT id, iin_bin, full_name, phone, kato_code FROM iszh.owners")
        existing_users = list(db.execute(
            text("SELECT id, iin_bin, phone, iszh_id FROM users")).mappings())
        local_by_iin = {r["iin_bin"]: r for r in existing_users if r["iin_bin"]}
        local_by_phone = {phone_key(r["phone"]): r for r in existing_users if phone_key(r["phone"])}
        seen_phones = set()

        rows, conflicts = [], 0
        for o in owners:
            if not o["iin_bin"]:
                continue
            loc = local_by_iin.get(o["iin_bin"])
            if (loc and loc["iszh_id"] is None and loc["phone"]
                    and (not o["phone"] or phone_key(loc["phone"]) != phone_key(o["phone"]))):
                conflicts += 1
                print(f"Конфликт личности: пользователь {loc['id']} не совпадает с владельцем из ИСЖ")
                continue

            # Проверяем, не занят ли этот телефон другим пользователем с иным ИИН
            pkey = phone_key(o["phone"])
            phone_val = o["phone"]
            if pkey:
                owner_by_phone = local_by_phone.get(pkey)
                if (owner_by_phone and owner_by_phone["iin_bin"] != o["iin_bin"]) or pkey in seen_phones:
                    phone_val = None
                else:
                    seen_phones.add(pkey)

            rows.append({
                "iszh_id": s(o["id"]),
                "iin_bin": o["iin_bin"],
                "full_name": o["full_name"],
                "phone": phone_val,
                "kato_code": o["kato_code"],
                "role": "owner",
                "iin_verified": True,
            })
        stats["users"] = upsert(db, models.User, rows, ["iin_bin"],
                                ["iszh_id", "full_name", "kato_code", "iin_verified"], keep=["phone"])
        stats["user_conflicts"] = conflicts
        user_map = id_map(db, "users")

        # 4. Животные. Ключ — номер ИНЖ (с учётом привязки по iszh_id, если бирка менялась).
        animals = read(src, """
                            SELECT id,
                                   inj_number,
                                   rfid_chip,
                                   species_id,
                                   breed_id,
                                   gender,
                                   birth_date,
                                   color_suit,
                                   owner_id,
                                   kato_code,
                                   status,
                                   mother_inj,
                                   identification_date
                            FROM iszh.animals""")
        blocked = {r[0] for r in db.execute(text("""
                                                 SELECT DISTINCT a.inj_number
                                                 FROM animals a
                                                          JOIN iszh_outbox o ON o.entity = 'animal' AND o.entity_id = a.id
                                                 WHERE o.status IN ('pending', 'waiting', 'error')"""))}
        animals = [a for a in animals if a["inj_number"] and a["inj_number"] not in blocked]

        existing_animals = list(db.execute(
            text("SELECT id, iszh_id, inj_number, rfid_chip FROM animals")).mappings())
        by_iszh_id = {str(r["iszh_id"]): r for r in existing_animals if r["iszh_id"] is not None}
        occupied_injs = {r["inj_number"]: r["id"] for r in existing_animals if r["inj_number"]}
        existing_rfids = {r["rfid_chip"]: r["inj_number"] for r in existing_animals if r["rfid_chip"]}

        seen_rfids = set()
        seen_iszh_ids = set()
        rows = []
        for a in animals:
            iszh_str = s(a["id"])
            if iszh_str in seen_iszh_ids:
                continue
            seen_iszh_ids.add(iszh_str)

            # Если запись с таким iszh_id уже есть в БД, но у неё старый/другой inj_number — синхронизируем inj_number
            loc_by_iszh = by_iszh_id.get(iszh_str)
            if loc_by_iszh and loc_by_iszh["inj_number"] != a["inj_number"]:
                if a["inj_number"] not in occupied_injs:
                    db.execute(
                        text("UPDATE animals SET inj_number = :inj WHERE id = :id"),
                        {"inj": a["inj_number"], "id": loc_by_iszh["id"]},
                    )
                    occupied_injs.pop(loc_by_iszh["inj_number"], None)
                    occupied_injs[a["inj_number"]] = loc_by_iszh["id"]
                else:
                    # Новый inj_number уже занят другой записью — оставляем старый inj_number, чтобы не упасть
                    a["inj_number"] = loc_by_iszh["inj_number"]

            rfid = a["rfid_chip"]
            if rfid:
                if (rfid in existing_rfids and existing_rfids[rfid] != a["inj_number"]) or rfid in seen_rfids:
                    rfid = None
                else:
                    seen_rfids.add(rfid)

            rows.append({
                "iszh_id": iszh_str, "inj_number": a["inj_number"], "rfid_chip": rfid,
                "species_id": a["species_id"], "breed_id": a["breed_id"], "gender": a["gender"],
                "birth_date": a["birth_date"], "color_suit": a["color_suit"],
                "owner_id": user_map.get(s(a["owner_id"])), "kato_code": a["kato_code"],
                "status": a["status"], "mother_inj": a["mother_inj"],
                "identification_date": a["identification_date"],
            })
        stats["animals"] = upsert(
            db, models.Animal, rows, ["inj_number"],
            [k for k in rows[0] if k not in ("inj_number", "owner_id")] if rows else [],
            soft=["owner_id"])
        animal_map = id_map(db, "animals")

        # 5. Перемещения
        movements = read(src, """
            SELECT id, animal_id, from_owner_id, to_owner_id, from_kato, to_kato,
                   vet_certificate, movement_date
            FROM iszh.movements""")
        rows = []
        for m in movements:
            animal_id = animal_map.get(s(m["animal_id"]))
            if animal_id is None:
                continue
            rows.append({
                "iszh_id": s(m["id"]), "animal_id": animal_id,
                "from_owner_id": user_map.get(s(m["from_owner_id"])),
                "to_owner_id": user_map.get(s(m["to_owner_id"])),
                "from_kato": m["from_kato"], "to_kato": m["to_kato"],
                "vet_certificate": m["vet_certificate"], "movement_date": m["movement_date"],
            })
        stats["movements"] = upsert(db, models.Movement, rows, ["iszh_id"],
                                    [k for k in rows[0] if k != "iszh_id"] if rows else [])

        # 6. Ветмероприятия → vaccinations
        events = read(src, """
            SELECT id, animal_id, event_type, disease_name, drug_or_test, result,
                   event_date, next_due_date, certificate_num
            FROM iszh.vet_events""")
        rows = []
        for e in events:
            animal_id = animal_map.get(s(e["animal_id"]))
            if animal_id is None:
                continue
            parts = [
                e["event_type"], e["disease_name"],
                f"результат: {e['result']}" if e["result"] else None,
                f"следующий срок: {e['next_due_date']}" if e["next_due_date"] else None,
            ]
            rows.append({
                "iszh_id": s(e["id"]), "animal_id": animal_id,
                "vaccine_name": e["drug_or_test"] or e["disease_name"] or e["event_type"]
                                or "Ветмероприятие",
                "done_at": e["event_date"], "status": "done",
                "certificate_num": e["certificate_num"],
                "note": "; ".join(p for p in parts if p),
            })
        stats["vet_events"] = upsert(db, models.Vaccination, rows, ["iszh_id"],
                                     [k for k in rows[0] if k != "iszh_id"] if rows else [])

        for t in ("species", "breeds"):
            db.execute(text(
                f"SELECT setval(pg_get_serial_sequence('{t}', 'id'), "
                f"COALESCE(MAX(id), 0) + 1, false) FROM {t}"))

        db.commit()
    except IntegrityError as e:
        db.rollback()
        print("sync IntegrityError detail:", str(getattr(e, "orig", e)).splitlines()[0][:300])
        raise
    except Exception:
        db.rollback()
        raise
    finally:
        db.close()
        src.dispose()
    return stats


def mark_sync(error: str | None = None) -> None:
    now = datetime.now(timezone.utc)
    vals = {"id": 1, "last_error": error, "last_error_at": now if error else None}
    if not error:
        vals["last_success_at"] = now
    db = SessionLocal()
    try:
        stmt = pg_insert(models.SyncState.__table__).values(**vals)
        db.execute(stmt.on_conflict_do_update(
            index_elements=["id"], set_={k: stmt.excluded[k] for k in vals if k != "id"}))
        db.commit()
    finally:
        db.close()


def full_sync() -> dict:
    try:
        pushed = push_pending()
        pulled = run_sync()
    except Exception as e:
        mark_sync(type(e).__name__)
        raise
    mark_sync()
    return {"push": pushed, "pull": pulled}


if __name__ == "__main__":
    print(full_sync())