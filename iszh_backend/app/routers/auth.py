import re
import secrets
from datetime import datetime, timedelta, timezone

from fastapi import APIRouter, Depends, HTTPException, Request
from sqlalchemy import delete, func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app import models, schemas
from app.config import settings
from app.database import get_db
from app.iszh_client import get_client
from app.routers.notifications import push_notification
from app.security import create_token, decode_token, hash_value, same
from app.sms import SmsError, send_sms

router = APIRouter(prefix="/auth", tags=["auth"])

RESEND_SECONDS = 60
MAX_CODES_PER_PHONE_HOUR = 5
MAX_CODES_PER_IP_HOUR = 20
MAX_ATTEMPTS = 3


def normalize_phone(raw: str) -> str:
    digits = re.sub(r"\D", "", raw)
    if len(digits) == 11 and digits[0] in "78":
        digits = digits[1:]
    if len(digits) != 10 or not digits.startswith("7"):
        raise HTTPException(422, "Введите казахстанский номер в формате +7 7XX XXX XX XX")
    return "+7" + digits


def phone_key(value: str | None) -> str:
    return re.sub(r"\D", "", value or "")[-10:]


def valid_iin(iin: str) -> bool:
    """Контрольная цифра ИИН/БИН."""
    d = [int(c) for c in iin]
    s = sum(d[i] * (i + 1) for i in range(11)) % 11
    if s == 10:
        w = [3, 4, 5, 6, 7, 8, 9, 10, 11, 1, 2]
        s = sum(d[i] * w[i] for i in range(11)) % 11
        if s == 10:
            return False
    return s == d[11]


def test_codes() -> dict[str, str]:
    result = {}
    if settings.is_prod:
        return result
    for item in settings.TEST_PHONES.split(","):
        if ":" in item:
            phone, code = item.strip().split(":", 1)
            result[phone.strip()] = code.strip()
    return result


def client_ip(request: Request) -> str:
    fwd = request.headers.get("x-forwarded-for")
    ip = fwd.split(",")[0].strip() if fwd else (request.client.host if request.client else "unknown")
    return ip[:64]


def _notify_login(db: Session, user_id: int, request: Request) -> None:
    ua = (request.headers.get("user-agent") or "").lower()
    if "android" in ua:
        platform = "Android"
    elif "iphone" in ua or "ipad" in ua or "ios" in ua:
        platform = "iOS"
    else:
        platform = "Устройство"

    almaty_tz = timezone(timedelta(hours=5))
    time_str = datetime.now(almaty_tz).strftime("%H:%M")

    push_notification(
        db,
        user_id=user_id,
        kind="security",
        title="Новый вход в аккаунт",
        body=f"{platform} · {time_str}",
    )


def find_user_by_phone(db: Session, phone: str) -> models.User | None:
    digits = func.regexp_replace(models.User.phone, "[^0-9]", "", "g")
    return db.scalar(select(models.User).where(func.right(digits, 10) == phone_key(phone)).limit(1))


def issue_tokens(db: Session, user: models.User) -> schemas.TokensOut:
    access = create_token(str(user.id), "access", timedelta(minutes=settings.ACCESS_TTL_MIN))
    refresh = secrets.token_urlsafe(48)
    db.add(models.RefreshToken(
        user_id=user.id, token_hash=hash_value(refresh),
        expires_at=datetime.now(timezone.utc) + timedelta(days=settings.REFRESH_TTL_DAYS)))
    db.commit()
    return schemas.TokensOut(access_token=access, refresh_token=refresh,
                             expires_in=settings.ACCESS_TTL_MIN * 60)


@router.post("/send-code")
def send_code(data: schemas.PhoneIn, request: Request, db: Session = Depends(get_db)):
    phone = normalize_phone(data.phone)
    ip = client_ip(request)
    now = datetime.now(timezone.utc)
    hour_ago = now - timedelta(hours=1)
    C = models.AuthCode

    last = db.scalar(select(C.created_at).where(C.phone == phone).order_by(C.created_at.desc()).limit(1))
    if last and (now - last).total_seconds() < RESEND_SECONDS:
        raise HTTPException(429, f"Повторная отправка возможна через {RESEND_SECONDS} секунд")
    by_phone = db.scalar(select(func.count()).select_from(C).where(C.phone == phone, C.created_at > hour_ago))
    by_ip = db.scalar(select(func.count()).select_from(C).where(C.ip == ip, C.created_at > hour_ago))
    if by_phone >= MAX_CODES_PER_PHONE_HOUR or by_ip >= MAX_CODES_PER_IP_HOUR:
        raise HTTPException(429, "Слишком много запросов, попробуйте позже")
    today = db.scalar(select(func.count()).select_from(C).where(C.created_at > now - timedelta(hours=24)))
    if today >= settings.SMS_DAILY_LIMIT:
        raise HTTPException(503, "Сервис входа временно недоступен, попробуйте позже")

    tests = test_codes()
    code = tests.get(phone) or f"{secrets.randbelow(10**4):04d}"
    db.execute(delete(C).where(C.created_at < now - timedelta(days=2)))
    row = C(phone=phone, code_hash=hash_value(code), ip=ip,
            expires_at=now + timedelta(minutes=settings.SMS_CODE_TTL_MIN))
    db.add(row)
    db.commit()

    if phone not in tests:
        try:
            send_sms(phone, f"Ваш код подтверждения: {code}. Никому его не сообщайте.")
        except SmsError as e:
            print("SMS не отправлено:", e)
            db.delete(row)                     # неудачная отправка не должна расходовать лимиты пользователя
            db.commit()
            raise HTTPException(502, "Не удалось отправить SMS, попробуйте позже")
    return {"ok": True, "retry_after": RESEND_SECONDS}


@router.post("/verify-code", response_model=schemas.VerifyOut)
def verify_code(data: schemas.VerifyIn, request: Request, db: Session = Depends(get_db)):
    phone = normalize_phone(data.phone)
    now = datetime.now(timezone.utc)
    C = models.AuthCode

    # FOR UPDATE: параллельные запросы по одному коду идут по очереди, счётчик попыток не обойти
    row = db.scalar(select(C).where(C.phone == phone, C.used.is_(False), C.expires_at > now)
                    .order_by(C.created_at.desc()).limit(1).with_for_update())
    if row is None or row.attempts >= MAX_ATTEMPTS:
        db.rollback()
        raise HTTPException(400, "Код не найден или истёк, запросите новый")

    # общий лимит неверных попыток по номеру за час, сколько бы кодов ни запрашивали
    failed = db.scalar(select(func.coalesce(func.sum(C.attempts), 0))
                       .where(C.phone == phone, C.created_at > now - timedelta(hours=1)))
    if failed >= 10:
        db.rollback()
        raise HTTPException(429, "Слишком много неверных попыток, попробуйте позже")

    if not same(row.code_hash, hash_value(data.code)):
        row.attempts += 1
        db.commit()
        raise HTTPException(400, "Неверный код")
    row.used = True
    db.commit()

    user = find_user_by_phone(db, phone)
    if user:
        _notify_login(db, user.id, request)
        return schemas.VerifyOut(is_new=False, tokens=issue_tokens(db, user))
    return schemas.VerifyOut(is_new=True,
                             registration_token=create_token(phone, "register", timedelta(minutes=15)))


@router.post("/register", response_model=schemas.TokensOut)
def register(data: schemas.RegisterIn, request: Request, db: Session = Depends(get_db)):
    if not data.consent:
        raise HTTPException(422, "Необходимо согласие на обработку персональных данных")
    phone = decode_token(data.registration_token, "register")["sub"]
    if settings.VALIDATE_IIN_CHECKSUM and not valid_iin(data.iin_bin):
        raise HTTPException(422, "Некорректный ИИН/БИН")
    if find_user_by_phone(db, phone):
        raise HTTPException(409, "Этот номер уже зарегистрирован, выполните вход")
    if db.scalar(select(models.User.id).where(models.User.iin_bin == data.iin_bin)):
        raise HTTPException(409, "Этот ИИН уже зарегистрирован с другим номером. Обратитесь к администратору")

    if data.kato_code and not db.get(models.Kato, data.kato_code):
        raise HTTPException(400, "Выбран несуществующий регион КАТО")

    # Сверка с ИСЖ: если владелец там есть, номер должен совпасть. Иначе можно «занять» чужой ИИН.
    try:
        owner = get_client().find_owner(data.iin_bin)
    except Exception as e:
        print("Проверка ИИН в ИСЖ не удалась:", type(e).__name__)
        raise HTTPException(503, "Не удалось проверить ИИН в ИСЖ, попробуйте позже")
    verified = False
    if owner:
        if phone_key(owner.get("phone")) != phone_key(phone):
            raise HTTPException(403, "Номер телефона не совпадает с данными в ИСЖ. "
                                     "Обратитесь к администратору для проверки")
        verified = True

    # Для роли vet сохраняем тип (private по умолчанию), для остальных — None
    vet_type = (data.vet_type or "private") if data.role == "vet" else None

    user = models.User(
        iin_bin=data.iin_bin,
        full_name=data.full_name.strip(),
        phone=phone,
        role=data.role,
        vet_type=vet_type,
        kato_code=data.kato_code,
        iin_verified=verified,
        consent_at=datetime.now(timezone.utc),
        consent_version=settings.CONSENT_VERSION,
    )
    db.add(user)
    try:
        db.flush()
        # Хозяйство создаём при регистрации только для роли owner
        if data.role == "owner" and data.farm_name and data.farm_name.strip():
            db.add(models.Farm(
                name=data.farm_name.strip(),
                farm_type="Крестьянское хозяйство",
                owner_id=user.id,
                kato_code=data.kato_code,
            ))
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(409, "Не удалось создать пользователя")
    db.refresh(user)
    _notify_login(db, user.id, request)
    return issue_tokens(db, user)

@router.post("/refresh", response_model=schemas.TokensOut)
def refresh(data: schemas.RefreshIn, db: Session = Depends(get_db)):
    R = models.RefreshToken
    row = db.scalar(select(R).where(R.token_hash == hash_value(data.refresh_token)))
    if row is None or row.revoked or row.expires_at < datetime.now(timezone.utc):
        raise HTTPException(401, "Сессия истекла, войдите заново")
    user = db.get(models.User, row.user_id)
    if user is None:
        raise HTTPException(401, "Пользователь не найден")
    row.revoked = True
    db.commit()
    return issue_tokens(db, user)


@router.post("/logout")
def logout(data: schemas.RefreshIn, db: Session = Depends(get_db)):
    R = models.RefreshToken
    row = db.scalar(select(R).where(R.token_hash == hash_value(data.refresh_token)))
    if row:
        row.revoked = True
        db.commit()
    return {"ok": True}
