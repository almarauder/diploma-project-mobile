from functools import lru_cache

from sqlalchemy import create_engine, text

from app.config import settings


class IszhSqlClient:
    """Имитация ИСЖ: пишем в схему iszh обычным SQL. Все методы идемпотентны (upsert)."""

    def __init__(self, url: str):
        self.engine = create_engine(
            url, pool_pre_ping=True, pool_size=3, max_overflow=2, pool_recycle=300
        )

    def _exec(self, sql: str, params: dict) -> str:
        with self.engine.begin() as conn:
            return str(conn.execute(text(sql), params).scalar_one())

    def upsert_owner(self, d: dict) -> str:
        return self._exec("""
            INSERT INTO iszh.owners (id, iin_bin, full_name, phone, kato_code)
            VALUES (:id, :iin_bin, :full_name, :phone, :kato_code)
            ON CONFLICT (iin_bin) DO UPDATE SET
                full_name = EXCLUDED.full_name,
                phone = EXCLUDED.phone,
                kato_code = EXCLUDED.kato_code
            RETURNING id""", d)

    def upsert_animal(self, d: dict) -> str:
        return self._exec("""
            INSERT INTO iszh.animals (id, inj_number, rfid_chip, species_id, breed_id, gender,
                birth_date, color_suit, owner_id, kato_code, status, mother_inj,
                identification_date, updated_at)
            VALUES (:id, :inj_number, :rfid_chip, :species_id, :breed_id, :gender,
                :birth_date, :color_suit, :owner_id, :kato_code, :status, :mother_inj,
                :identification_date, now())
            ON CONFLICT (inj_number) DO UPDATE SET
                rfid_chip = EXCLUDED.rfid_chip,
                species_id = EXCLUDED.species_id,
                breed_id = EXCLUDED.breed_id,
                gender = EXCLUDED.gender,
                birth_date = EXCLUDED.birth_date,
                color_suit = EXCLUDED.color_suit,
                owner_id = EXCLUDED.owner_id,
                kato_code = EXCLUDED.kato_code,
                status = EXCLUDED.status,
                mother_inj = EXCLUDED.mother_inj,
                identification_date = EXCLUDED.identification_date,
                updated_at = now()
            RETURNING id""", d)

    def add_movement(self, d: dict) -> str:
        return self._exec("""
            INSERT INTO iszh.movements (id, animal_id, from_owner_id, to_owner_id,
                from_kato, to_kato, vet_certificate, movement_date)
            VALUES (:id, :animal_id, :from_owner_id, :to_owner_id,
                :from_kato, :to_kato, :vet_certificate, :movement_date)
            ON CONFLICT (id) DO UPDATE SET
                to_owner_id = EXCLUDED.to_owner_id,
                to_kato = EXCLUDED.to_kato,
                vet_certificate = EXCLUDED.vet_certificate
            RETURNING id""", d)

    def add_vet_event(self, d: dict) -> str:
        return self._exec("""
            INSERT INTO iszh.vet_events (id, animal_id, event_type, disease_name, drug_or_test,
                result, event_date, next_due_date, certificate_num)
            VALUES (:id, :animal_id, :event_type, :disease_name, :drug_or_test,
                :result, :event_date, :next_due_date, :certificate_num)
            ON CONFLICT (id) DO UPDATE SET
                drug_or_test = EXCLUDED.drug_or_test,
                event_date = EXCLUDED.event_date,
                certificate_num = EXCLUDED.certificate_num
            RETURNING id""", d)
    def find_owner(self, iin_bin: str) -> dict | None:
        """Владелец в ИСЖ по ИИН/БИН (для проверки при регистрации)."""
        with self.engine.connect() as conn:
            row = conn.execute(text("SELECT id, phone FROM iszh.owners WHERE iin_bin = :i"),
                               {"i": iin_bin}).mappings().first()
        return dict(row) if row else None


class IszhHttpClient:
    """Заглушка под настоящий API государственной ИСЖ.
    Методы и аргументы те же, что у IszhSqlClient: когда будет доступ к API,
    реализуем их здесь через httpx, остальной код менять не придётся."""
    def find_owner(self, iin_bin): raise NotImplementedError("API ИСЖ ещё не подключён")
    def upsert_owner(self, d): raise NotImplementedError("API ИСЖ ещё не подключён")
    def upsert_animal(self, d): raise NotImplementedError("API ИСЖ ещё не подключён")
    def add_movement(self, d): raise NotImplementedError("API ИСЖ ещё не подключён")
    def add_vet_event(self, d): raise NotImplementedError("API ИСЖ ещё не подключён")


@lru_cache
def get_client():
    if settings.ISZH_MODE == "sql":
        if not settings.SOURCE_DATABASE_URL:
            raise RuntimeError("SOURCE_DATABASE_URL не задан в .env")
        return IszhSqlClient(settings.SOURCE_DATABASE_URL)
    return IszhHttpClient()