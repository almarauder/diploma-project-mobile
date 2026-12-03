from datetime import datetime, timezone

from sqlalchemy import event, inspect, insert
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.orm import Session

from app import models

ANIMAL_FIELDS = [
    "inj_number", "rfid_chip", "species_id", "breed_id", "gender", "birth_date",
    "color_suit", "owner_id", "kato_code", "status", "mother_inj", "identification_date",
]
USER_FIELDS = ["iin_bin", "full_name", "phone", "kato_code"]


def _changed(obj, fields) -> bool:
    attrs = inspect(obj).attrs
    return any(attrs[f].history.has_changes() for f in fields)


@event.listens_for(Session, "after_flush")
def queue_for_iszh(session, flush_context):
    """Когда приложение создаёт/меняет данные, которые есть в ИСЖ,
    кладём запись в очередь iszh_outbox (в той же транзакции)."""
    items = []
    affected_users: set[int] = set()

    for obj in session.new:
        if isinstance(obj, models.Animal):
            items.append(("animal", obj.id))
            if obj.owner_id:
                affected_users.add(obj.owner_id)
        elif isinstance(obj, models.Movement):
            items.append(("movement", obj.id))
            if obj.from_owner_id:
                affected_users.add(obj.from_owner_id)
            if obj.to_owner_id:
                affected_users.add(obj.to_owner_id)
        elif isinstance(obj, models.Vaccination) and obj.status == "done":
            items.append(("vet_event", obj.id))
            if obj.vet_id:
                affected_users.add(obj.vet_id)

    for obj in session.dirty:
        if isinstance(obj, models.Animal) and _changed(obj, ANIMAL_FIELDS):
            items.append(("animal", obj.id))
            if obj.owner_id:
                affected_users.add(obj.owner_id)
        elif isinstance(obj, models.User) and obj.iszh_id and _changed(obj, USER_FIELDS):
            items.append(("owner", obj.id))
            affected_users.add(obj.id)
        elif (isinstance(obj, models.Vaccination) and obj.status == "done"
              and not obj.iszh_id and _changed(obj, ["status", "done_at"])):
            items.append(("vet_event", obj.id))
            if obj.vet_id:
                affected_users.add(obj.vet_id)

    if items:
        conn = session.connection()
        conn.execute(
            insert(models.IszhOutbox.__table__),
            [{"entity": e, "entity_id": i} for e, i in items],
        )

        if affected_users:
            hour_bucket = datetime.now(timezone.utc).strftime("%Y%m%d%H")
            notif_rows = [
                {
                    "user_id": uid,
                    "kind": "sync",
                    "title": "Данные синхронизированы",
                    "body": "Все изменения сохранены",
                    "dedupe_key": f"sync-{uid}-{hour_bucket}",
                }
                for uid in affected_users
            ]
            conn.execute(
                pg_insert(models.Notification.__table__)
                .values(notif_rows)
                .on_conflict_do_nothing(index_elements=["user_id", "dedupe_key"])
            )
