from datetime import datetime, timezone

from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app import models
from app.config import settings
from app.database import get_db
from app.routers.notifications import refresh_notifications, unread_count
from app.routers.tasks import sort_items, task_items
from app.security import current_user, greeting_name
from app.stats import farm_stats

router = APIRouter(tags=["me"])


@router.get("/me")
def me(user: models.User = Depends(current_user)):
    return {
        "id": user.id,
        "full_name": user.full_name,
        "greeting_name": greeting_name(user.full_name),
        "phone": user.phone,
        "role": user.role,
        "kato_code": user.kato_code,
        "iin_verified": bool(user.iin_verified),
        "consent_required": user.consent_version != settings.CONSENT_VERSION,
    }


@router.post("/me/consent")
def accept_consent(user: models.User = Depends(current_user), db: Session = Depends(get_db)):
    user.consent_at = datetime.now(timezone.utc)
    user.consent_version = settings.CONSENT_VERSION
    db.commit()
    return {"ok": True}


@router.get("/home")
def home(user: models.User = Depends(current_user), db: Session = Depends(get_db)):
    refresh_notifications(db, user)
    items = [i for i in task_items(db, user) if i.status != "done"]
    sort_items(items)
    overdue = sum(1 for i in items if i.status == "overdue")
    return {
        "greeting_name": greeting_name(user.full_name),
        **farm_stats(db, user),
        "tasks_preview": items[:3],
        "tasks_counts": {"overdue": overdue, "upcoming": len(items) - overdue},
        "unread_notifications": unread_count(db, user),
    }