"""Проверка обеих баз перед синхронизацией.  Запуск из iszh_backend:  python check_db.py"""
from sqlalchemy import create_engine, inspect

from app import models  # noqa: F401  (регистрирует таблицы)
from app.config import settings
from app.database import Base

SCHEMA = "iszh"

NEED = {
    "kato": ["code", "name_ru", "parent_code"],
    "species": ["id", "code", "name_ru"],
    "breeds": ["id", "species_id", "name_ru"],
    "owners": ["id", "iin_bin", "full_name", "phone", "kato_code"],
    "animals": ["id", "inj_number", "rfid_chip", "species_id", "breed_id", "gender",
                "birth_date", "color_suit", "owner_id", "kato_code", "status",
                "mother_inj", "identification_date", "updated_at"],
    "vet_events": ["id", "animal_id", "event_type", "disease_name", "drug_or_test",
                   "result", "event_date", "next_due_date", "certificate_num"],
    "movements": ["id", "animal_id", "from_owner_id", "to_owner_id", "from_kato",
                  "to_kato", "vet_certificate", "movement_date"],
}

# на этих колонках должен быть PK или UNIQUE (нужно для ON CONFLICT)
NEED_UNIQUE = {
    "kato": "code", "species": "id", "breeds": "id", "owners": "iin_bin",
    "animals": "inj_number", "vet_events": "id", "movements": "id",
}


def unique_sets(insp, table):
    sets = []
    pk = insp.get_pk_constraint(table, schema=SCHEMA).get("constrained_columns") or []
    if pk:
        sets.append(tuple(pk))
    for u in insp.get_unique_constraints(table, schema=SCHEMA):
        sets.append(tuple(u["column_names"]))
    for ix in insp.get_indexes(table, schema=SCHEMA):
        if ix.get("unique"):
            sets.append(tuple(ix["column_names"]))
    return sets


def check_iszh() -> bool:
    print("=== ИСЖ (SOURCE_DATABASE_URL) ===")
    if not settings.SOURCE_DATABASE_URL:
        print("!! SOURCE_DATABASE_URL не задан в .env")
        return False
    engine = create_engine(settings.SOURCE_DATABASE_URL, pool_pre_ping=True)
    print("Подключение:", engine.url.render_as_string(hide_password=True))
    insp = inspect(engine)
    schemas = [s for s in insp.get_schema_names()
               if not s.startswith("pg_") and s != "information_schema"]
    print("Схемы в базе:", schemas)
    if SCHEMA not in schemas:
        print(f"!! Нет схемы «{SCHEMA}». Уточни у напарника, как она называется.")
        return False

    ok = True
    tables = insp.get_table_names(schema=SCHEMA)
    for table, cols in NEED.items():
        if table not in tables:
            print(f"!! нет таблицы {SCHEMA}.{table}")
            ok = False
            continue
        have = {c["name"] for c in insp.get_columns(table, schema=SCHEMA)}
        missing = [c for c in cols if c not in have]
        if missing:
            print(f"!! {SCHEMA}.{table}: нет колонок {missing}")
            ok = False
        elif (NEED_UNIQUE[table],) not in unique_sets(insp, table):
            print(f"!! {SCHEMA}.{table}: на колонке {NEED_UNIQUE[table]} нет PK/UNIQUE")
            ok = False
        else:
            print(f"OK {SCHEMA}.{table}")
    return ok


def check_ours() -> bool:
    print("\n=== Наша БД (DATABASE_URL) ===")
    engine = create_engine(settings.DATABASE_URL, pool_pre_ping=True)
    print("Подключение:", engine.url.render_as_string(hide_password=True))
    insp = inspect(engine)
    tables = set(insp.get_table_names())

    ok = True
    for t in Base.metadata.sorted_tables:       # ожидаемая структура берётся из models.py
        if t.name not in tables:
            print(f"!! нет таблицы {t.name}")
            ok = False
            continue
        have = {c["name"] for c in insp.get_columns(t.name)}
        missing = [c.name for c in t.columns if c.name not in have]
        if missing:
            print(f"!! {t.name}: нет колонок {missing}")
            ok = False
        else:
            print(f"OK {t.name}")
    return ok


if __name__ == "__main__":
    a = check_iszh()
    b = check_ours()
    if settings.SOURCE_DATABASE_URL == settings.DATABASE_URL:
        print("\n!! DATABASE_URL и SOURCE_DATABASE_URL одинаковые: проверь, что не перепутал проекты")
    print("\nИТОГ:", "всё готово к синхронизации" if a and b
          else "есть проблемы, см. строки с !! (отправь вывод напарнику или мне)")