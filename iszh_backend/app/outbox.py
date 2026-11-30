from sqlalchemy import event, inspect, insert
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

    for obj in session.new:
        if isinstance(obj, models.Animal):
            items.append(("animal", obj.id))
        elif isinstance(obj, models.Movement):
            items.append(("movement", obj.id))
        elif isinstance(obj, models.Vaccination) and obj.status == "done":
            items.append(("vet_event", obj.id))

    for obj in session.dirty:
        if isinstance(obj, models.Animal) and _changed(obj, ANIMAL_FIELDS):
            items.append(("animal", obj.id))
        elif isinstance(obj, models.User) and obj.iszh_id and _changed(obj, USER_FIELDS):
            items.append(("owner", obj.id))
        elif (isinstance(obj, models.Vaccination) and obj.status == "done"
              and not obj.iszh_id and _changed(obj, ["status", "done_at"])):
            items.append(("vet_event", obj.id))

    if items:
        session.connection().execute(
            insert(models.IszhOutbox.__table__),
            [{"entity": e, "entity_id": i} for e, i in items],
        )