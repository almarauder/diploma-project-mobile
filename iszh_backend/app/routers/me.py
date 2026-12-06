import secrets
from datetime import datetime, timezone
from pathlib import Path

from fastapi import APIRouter, Depends, File, HTTPException, UploadFile
from sqlalchemy.orm import Session

from app import models, schemas
from app.config import settings
from app.database import get_db
from app.routers.notifications import refresh_notifications, unread_count
from app.routers.reference import _resolve_kato_full_name
from app.routers.tasks import sort_items, task_items
from app.security import current_user, greeting_name
from app.stats import farm_stats

router = APIRouter(tags=["me"])

UPLOAD_DIR = Path("storage/uploads")
UPLOAD_DIR.mkdir(parents=True, exist_ok=True)
ALLOWED_IMAGE_TYPES = {"image/jpeg": ".jpg", "image/png": ".png", "image/webp": ".webp"}
MAX_IMAGE_BYTES = 8 * 1024 * 1024  # 8 МБ


def _serialize_me(db: Session, user: models.User) -> dict:
    return {
        "id": user.id,
        "full_name": user.full_name,
        "greeting_name": greeting_name(user.full_name),
        "phone": user.phone,
        "email": user.email,
        "birth_date": user.birth_date,
        "avatar_url": user.avatar_url,
        "role": user.role,
        "kato_code": user.kato_code,
        "region_name": _resolve_kato_full_name(db, user.kato_code),
        "iin_verified": bool(user.iin_verified),
        "consent_required": user.consent_version != settings.CONSENT_VERSION,
    }


@router.get("/me")
def me(user: models.User = Depends(current_user), db: Session = Depends(get_db)):
    return _serialize_me(db, user)


@router.patch("/me")
def update_me(
    data: schemas.MeUpdate,
    user: models.User = Depends(current_user),
    db: Session = Depends(get_db),
):
    updates = data.model_dump(exclude_unset=True)
    if "kato_code" in updates and updates["kato_code"]:
        if not db.get(models.Kato, updates["kato_code"]):
            raise HTTPException(400, "Выбран несуществующий регион КАТО")
    for k, v in updates.items():
        setattr(user, k, v.strip() if isinstance(v, str) else v)
    db.commit()
    db.refresh(user)
    return _serialize_me(db, user)


@router.post("/me/upload-photo")
async def upload_photo(
    file: UploadFile = File(...),
    user: models.User = Depends(current_user),
):
    """Загрузка фото животного или аватарки пользователя."""
    ext = ALLOWED_IMAGE_TYPES.get(file.content_type or "")
    if not ext:
        raise HTTPException(400, "Поддерживаются только изображения JPG, PNG или WebP")
    content = await file.read()
    if len(content) > MAX_IMAGE_BYTES:
        raise HTTPException(413, "Размер фото не должен превышать 8 МБ")

    fname = f"u{user.id}_{secrets.token_hex(8)}{ext}"
    (UPLOAD_DIR / fname).write_bytes(content)
    return {"url": f"/uploads/{fname}"}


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