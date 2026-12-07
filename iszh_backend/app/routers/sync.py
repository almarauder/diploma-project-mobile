import threading

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import text
from sqlalchemy.orm import Session

from app import models
from app.database import get_db
from app.iszh_push import push_pending
from app.sync_iszh import full_sync, run_sync

router = APIRouter(prefix="/sync", tags=["sync"])
_sync_lock = threading.Lock()


def _call(fn):
    if not _sync_lock.acquire(blocking=False):
        raise HTTPException(409, "Синхронизация уже выполняется, дождитесь завершения")
    try:
        return {"status": "ok", "result": fn()}
    except Exception as e:
        print("Ошибка синхронизации:", type(e).__name__)
        raise HTTPException(500, f"Ошибка синхронизации: {type(e).__name__}")
    finally:
        _sync_lock.release()


@router.post("/iszh")
def sync_all():
    return _call(full_sync)


@router.post("/push")
def push():
    return _call(push_pending)


@router.post("/pull")
def pull():
    return _call(run_sync)


@router.get("/status")
def status(db: Session = Depends(get_db)):
    queue = {
        s: n
        for s, n in db.execute(
            text("SELECT status, count(*) FROM iszh_outbox GROUP BY status")
        )
    }
    errors = [
        dict(r)
        for r in db.execute(
            text(
                "SELECT id, entity, entity_id, attempts, last_error FROM iszh_outbox "
                "WHERE status = 'error' ORDER BY id DESC LIMIT 20"
            )
        ).mappings()
    ]
    state = db.get(models.SyncState, 1)
    return {
        "queue": queue,
        "errors": errors,
        "last_success_at": state.last_success_at if state else None,
        "last_error": state.last_error if state else None,
        "last_error_at": state.last_error_at if state else None,
    }