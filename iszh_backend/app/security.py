import hashlib
import hmac
import secrets
from datetime import datetime, timedelta, timezone

import jwt
from fastapi import Depends, Header, HTTPException
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy import and_, false, or_, select, true
from sqlalchemy.orm import Session

from app import models
from app.config import settings
from app.database import get_db

bearer = HTTPBearer(auto_error=False)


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


# ───── ролевые помощники ─────
def is_qa_admin(user: models.User) -> bool:
    return user.role == "qa_admin"


def is_admin(user: models.User) -> bool:
    return user.role in ("admin", "qa_admin")


def is_vet(user: models.User) -> bool:
    return user.role in ("vet", "qa_admin")


def is_state_vet(user: models.User) -> bool:
    return user.role == "qa_admin" or (user.role == "vet" and user.vet_type == "state")


def is_staff(user: models.User) -> bool:
    """Обратная совместимость: полный сквозной доступ только у qa_admin (тестировщик)."""
    return user.role == "qa_admin"


def _kato_prefix(code: str) -> str:
    """9-значный КАТО РК: XX0000000 -> область 'XX', XXXX00000 -> район 'XXXX'."""
    stripped = code.rstrip("0")
    if len(stripped) <= 2:
        return code[:2]
    if len(stripped) <= 4:
        return code[:4]
    return code


def accessible_farm_ids(user: models.User):
    """Подзапрос ID хозяйств, к которым у пользователя есть доступ."""
    if user.role == "qa_admin":
        return select(models.Farm.id)
    if user.role == "owner":
        return select(models.Farm.id).where(models.Farm.owner_id == user.id)
    if user.role == "worker":
        return select(models.FarmMember.farm_id).where(
            models.FarmMember.user_id == user.id,
            models.FarmMember.status == "active",
        )
    if user.role == "vet":
        contract_farms = select(models.FarmMember.farm_id).where(
            models.FarmMember.user_id == user.id,
            models.FarmMember.member_role == "private_vet",
            models.FarmMember.status == "active",
        )
        req_farms = select(models.VetRequest.farm_id).where(
            models.VetRequest.vet_id == user.id,
            models.VetRequest.farm_id.is_not(None),
            models.VetRequest.status == "accepted",
        )
        conds = [models.Farm.id.in_(contract_farms), models.Farm.id.in_(req_farms)]
        if user.vet_type == "state":
            kato_subq = select(models.VetKatoAssignment.kato_code).where(
                models.VetKatoAssignment.vet_id == user.id
            )
            conds.append(models.Farm.kato_code.in_(kato_subq))
        return select(models.Farm.id).where(or_(*conds))
    return select(models.Farm.id).where(false())


def animals_filter(user: models.User):
    """Условие SQL: какие животные доступны пользователю в зависимости от его роли."""
    A = models.Animal
    if user.role == "qa_admin":
        return true()

    if user.role == "owner":
        own_farms = select(models.Farm.id).where(models.Farm.owner_id == user.id)
        return or_(A.owner_id == user.id, A.farm_id.in_(own_farms))

    if user.role == "worker":
        # Работник видит животных своей фермы (или только назначенного загона, если pen_id указан)
        FM = models.FarmMember
        farm_wide = select(FM.farm_id).where(
            FM.user_id == user.id, FM.status == "active", FM.pen_id.is_(None)
        )
        pen_only = select(FM.pen_id).where(
            FM.user_id == user.id, FM.status == "active", FM.pen_id.is_not(None)
        )
        return or_(A.farm_id.in_(farm_wide), A.pen_id.in_(pen_only))

    if user.role == "vet":
        FM, VR = models.FarmMember, models.VetRequest
        # 1. Контрактный ветврач фермы
        contract_farms = select(FM.farm_id).where(
            FM.user_id == user.id, FM.member_role == "private_vet", FM.status == "active"
        )
        # 2. Принятые заявки на конкретное животное или на всю ферму
        req_animals = select(VR.animal_id).where(
            VR.vet_id == user.id, VR.animal_id.is_not(None), VR.status == "accepted"
        )
        req_farms = select(VR.farm_id).where(
            VR.vet_id == user.id, VR.farm_id.is_not(None), VR.status == "accepted"
        )
        conds = [
            A.farm_id.in_(contract_farms),
            A.id.in_(req_animals),
            A.farm_id.in_(req_farms),
        ]
        # 3. Если госветврач (state) — видит животных в закреплённых КАТО
        if user.vet_type == "state":
            assigned_katos = select(models.VetKatoAssignment.kato_code).where(
                models.VetKatoAssignment.vet_id == user.id
            )
            conds.append(A.kato_code.in_(assigned_katos))
        return or_(*conds)

    # Обычный admin и moderator в боевом режиме не видят скот фермеров без спора
    return false()


def accessible_animal_ids(user: models.User):
    return select(models.Animal.id).where(animals_filter(user))


def get_animal_for(db: Session, user: models.User, animal_id: int) -> models.Animal:
    animal = db.scalar(select(models.Animal).where(models.Animal.id == animal_id,
                                                   animals_filter(user)))
    if animal is None:
        raise HTTPException(404, "Животное не найдено")
    return animal


def greeting_name(full_name: str) -> str:
    """ФИО «Фамилия Имя Отчество» → «Имя»."""
    parts = (full_name or "").split()
    return parts[1] if len(parts) >= 2 else (parts[0] if parts else "")