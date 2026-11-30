"""
Синхронизация с ИСЖ (схема iszh).

  push_pending()  наши изменения → ИСЖ        (app/iszh_push.py)
  run_sync()      данные ИСЖ → наша БД        (этот файл)
  full_sync()     сначала push, потом pull

Запуск из консоли:  python -m app.sync_iszh
Через API:          POST /sync/iszh
"""
from sqlalchemy import create_engine, text
from sqlalchemy.dialects.postgresql import insert as pg_insert

from app import models
from app.config import settings
from app.database import Base, SessionLocal, engine
from app.iszh_push import push_pending


def read(src, sql: str) -> list[dict]:
    with src.connect() as conn:
        return [dict(r) for r in conn.execute(text(sql)).mappings()]


def upsert(db, model, rows: list[dict], conflict: list[str], update: list[str]) -> int:
    """Вставить; если запись с таким ключом уже есть — обновить только поля из update."""
    for i in range(0, len(rows), 1000):
        stmt = pg_insert(model.__table__).values(rows[i:i + 1000])
        stmt = stmt.on_conflict_do_update(
            index_elements=conflict,
            set_={c: stmt.excluded[c] for c in update},
        )
        db.execute(stmt)
    return len(rows)


def s(x):
    return str(x) if x is not None else None


def id_map(db, table: str) -> dict[str, int]:
    """UUID из ИСЖ → наш id"""
    rows = db.execute(text(f"SELECT iszh_id, id FROM {table} WHERE iszh_id IS NOT NULL"))
    return {str(r[0]): r[1] for r in rows}


def run_sync() -> dict:
    if not settings.SOURCE_DATABASE_URL:
        raise RuntimeError("SOURCE_DATABASE_URL не задан в .env")

    Base.metadata.create_all(bind=engine)   # на случай, если таблица очереди ещё не создана

    src = create_engine(settings.SOURCE_DATABASE_URL, pool_pre_ping=True)
    db = SessionLocal()
    stats = {}
    try:
        # 1. КАТО (ссылается само на себя: сначала без parent_code, потом с ним)
        kato = read(src, "SELECT code, name_ru, parent_code FROM iszh.kato")
        upsert(db, models.Kato, [{**k, "parent_code": None} for k in kato],
               ["code"], ["name_ru"])
        stats["kato"] = upsert(db, models.Kato, kato, ["code"], ["name_ru", "parent_code"])

        # 2. Виды и породы (id такие же, как в ИСЖ)
        species = read(src, "SELECT id, code, name_ru FROM iszh.species")
        stats["species"] = upsert(db, models.Species, species, ["id"], ["code", "name_ru"])
        breeds = read(src, "SELECT id, species_id, name_ru FROM iszh.breeds")
        stats["breeds"] = upsert(db, models.Breed, breeds, ["id"], ["species_id", "name_ru"])

        # 3. Владельцы → users (роль не трогаем, если пользователь уже есть)
        owners = read(src, "SELECT id, iin_bin, full_name, phone, kato_code FROM iszh.owners")
        rows = [{
            "iszh_id": s(o["id"]), "iin_bin": o["iin_bin"], "full_name": o["full_name"],
            "phone": o["phone"], "kato_code": o["kato_code"], "role": "owner",
        } for o in owners]
        stats["users"] = upsert(db, models.User, rows, ["iin_bin"],
                                ["iszh_id", "full_name", "phone", "kato_code"])
        user_map = id_map(db, "users")

        # 4. Животные. Ключ — номер ИНЖ.
        # Обновляем ТОЛЬКО поля из ИСЖ. Наши (name, photo_url, tag_number,
        # farm_id, pen_id, health_status, notes) не трогаем.
        animals = read(src, """
            SELECT id, inj_number, rfid_chip, species_id, breed_id, gender, birth_date,
                   color_suit, owner_id, kato_code, status, mother_inj, identification_date
            FROM iszh.animals""")

        # не затираем животных с неотправленными изменениями
        blocked = {r[0] for r in db.execute(text("""
            SELECT DISTINCT a.inj_number FROM animals a
            JOIN iszh_outbox o ON o.entity = 'animal' AND o.entity_id = a.id
            WHERE o.status IN ('pending', 'waiting', 'error')"""))}
        animals = [a for a in animals if a["inj_number"] not in blocked]

        rows = [{
            "iszh_id": s(a["id"]), "inj_number": a["inj_number"], "rfid_chip": a["rfid_chip"],
            "species_id": a["species_id"], "breed_id": a["breed_id"], "gender": a["gender"],
            "birth_date": a["birth_date"], "color_suit": a["color_suit"],
            "owner_id": user_map.get(s(a["owner_id"])), "kato_code": a["kato_code"],
            "status": a["status"], "mother_inj": a["mother_inj"],
            "identification_date": a["identification_date"],
        } for a in animals]
        stats["animals"] = upsert(db, models.Animal, rows, ["inj_number"],
                                  [k for k in rows[0] if k != "inj_number"] if rows else [])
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

        # Счётчики id у species/breeds сдвигаем (вставляли с явными id)
        for t in ("species", "breeds"):
            db.execute(text(
                f"SELECT setval(pg_get_serial_sequence('{t}', 'id'), "
                f"COALESCE(MAX(id), 0) + 1, false) FROM {t}"))

        db.commit()
    except Exception:
        db.rollback()
        raise
    finally:
        db.close()
        src.dispose()
    return stats


def full_sync() -> dict:
    """Сначала отправляем наши изменения в ИСЖ, потом забираем свежее оттуда."""
    Base.metadata.create_all(bind=engine)
    pushed = push_pending()
    pulled = run_sync()
    return {"push": pushed, "pull": pulled}


if __name__ == "__main__":
    print(full_sync())