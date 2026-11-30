from fastapi import APIRouter, HTTPException
from sqlalchemy import text

from app.database import SessionLocal
from app.iszh_push import push_pending
from app.sync_iszh import full_sync, run_sync

router = APIRouter(prefix="/sync", tags=["sync"])


def _call(fn):
    try:
        return {"status": "ok", "result": fn()}
    except Exception as e:
        raise HTTPException(500, f"Ошибка синхронизации: {e}")


@router.post("/iszh")      # отправить в ИСЖ + забрать из ИСЖ
def sync_all():
    return _call(full_sync)


@router.post("/push")      # только отправить в ИСЖ
def push():
    return _call(push_pending)


@router.post("/pull")      # только забрать из ИСЖ
def pull():
    return _call(run_sync)


@router.get("/status")     # состояние очереди и ошибки
def status():
    db = SessionLocal()
    try:
        queue = {s: n for s, n in db.execute(
            text("SELECT status, count(*) FROM iszh_outbox GROUP BY status"))}
        errors = [dict(r) for r in db.execute(text(
            "SELECT id, entity, entity_id, attempts, last_error FROM iszh_outbox "
            "WHERE status = 'error' ORDER BY id DESC LIMIT 20")).mappings()]
        return {"queue": queue, "errors": errors}
    finally:
        db.close()