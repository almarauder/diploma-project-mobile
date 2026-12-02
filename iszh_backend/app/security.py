import hashlib
import hmac
import secrets
from datetime import datetime, timedelta, timezone

import jwt
from fastapi import Depends, Header, HTTPException
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy import or_, select, true
from sqlalchemy.orm import Session

from app import models
from app.config import settings
from app.database import get_db

bearer = HTTPBearer(auto_error=False)
STAFF_ROLES = ("admin", "vet")      # видят всех животных; обычный владелец только своих


def same(a: str, b: str) -> bool:
    return secrets.compare_digest(a.encode(), b.encode())


def hash_value(value: str) -> str:
    return hmac.new(settings.JWT_SECRET.encode(), value.encode(), hashlib.sha256).hexdigest()


def create_token(sub: str, purpose: str, ttl: timedelta) -> str:
    now = datetime.now(timezone.utc)
    payload = {"sub": sub, "purpose": purpose, "iat": now, "exp": now + ttl}
    return jwt.encode(payload, settings.JWT_SECRET, algorithm="HS256")


def decode_token(token: str, purpose: str) -> dict:
    try:
        payload = jwt.decode(token, settings.JWT_SECRET, algorithms=["HS256"])
    except jwt.PyJWTError:
        raise HTTPException(401, "Недействительный или просроченный токен")
    if payload.get("purpose") != purpose:
        raise HTTPException(401, "Недействительный токен")
    return payload


def current_user(creds: HTTPAuthorizationCredentials | None = Depends(bearer),
                 db: Session = Depends(get_db)) -> models.User:
    if creds is None:
        raise HTTPException(401, "Требуется вход", headers={"WWW-Authenticate": "Bearer"})
    payload = decode_token(creds.credentials, "access")
    user = db.get(models.User, int(payload["sub"]))
    if user is None:
        raise HTTPException(401, "Пользователь не найден")
    return user


def require_admin_key(x_admin_key: str | None = Header(None)):
    """Служебные методы (/sync/*)."""
    if not settings.ADMIN_API_KEY:
        return
    if not x_admin_key or not same(x_admin_key, settings.ADMIN_API_KEY):
        raise HTTPException(401, "Нет доступа")


# ───── права доступа ─────
def is_staff(user: models.User) -> bool:
    return user.role in STAFF_ROLES


def animals_filter(user: models.User):
    """Условие SQL: какие животные доступны пользователю."""
    if is_staff(user):
        return true()
    own_farms = select(models.Farm.id).where(models.Farm.owner_id == user.id)
    return or_(models.Animal.owner_id == user.id, models.Animal.farm_id.in_(own_farms))


def accessible_animal_ids(user: models.User):
    return select(models.Animal.id).where(animals_filter(user))


def get_animal_for(db: Session, user: models.User, animal_id: int) -> models.Animal:
    animal = db.scalar(select(models.Animal).where(models.Animal.id == animal_id,
                                                   animals_filter(user)))
    if animal is None:
        raise HTTPException(404, "Животное не найдено")   # 404, а не 403: не раскрываем, что оно существует
    return animal


def greeting_name(full_name: str) -> str:
    """ФИО «Фамилия Имя Отчество» → «Имя»."""
    parts = (full_name or "").split()
    return parts[1] if len(parts) >= 2 else (parts[0] if parts else "")