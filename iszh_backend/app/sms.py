import httpx

from app.config import settings


class SmsError(Exception):
    pass


def mask_phone(phone: str) -> str:
    return phone[:5] + "***" + phone[-2:] if len(phone) > 7 else "***"


def _mobizon(phone: str, text: str) -> None:
    data = {"recipient": phone.lstrip("+"), "text": text, "output": "json"}
    if settings.SMS_SENDER:
        data["from"] = settings.SMS_SENDER
    r = httpx.post(f"{settings.MOBIZON_API_URL.rstrip('/')}/service/message/sendsmsmessage",
                   params={"apiKey": settings.MOBIZON_API_KEY}, data=data, timeout=15)
    r.raise_for_status()
    if r.json().get("code") != 0:                  # код 0 = успех; всё остальное считаем ошибкой
        raise SmsError("Mobizon отклонил отправку")


def _smsc(phone: str, text: str) -> None:
    data = {"login": settings.SMSC_LOGIN, "psw": settings.SMSC_PASSWORD, "phones": phone.lstrip("+"),
            "mes": text, "charset": "utf-8", "fmt": 3}
    if settings.SMS_SENDER:
        data["sender"] = settings.SMS_SENDER
    r = httpx.post("https://smsc.kz/sys/send.php", data=data, timeout=15)
    r.raise_for_status()
    body = r.json()
    if "error" in body or "id" not in body:
        raise SmsError("SMSC отклонил отправку")


def send_sms(phone: str, text: str) -> None:
    """Любая неудача = исключение SmsError, мы никогда не делаем вид, что SMS ушло."""
    provider = settings.SMS_PROVIDER
    try:
        if provider == "mobizon":
            _mobizon(phone, text)
        elif provider == "smsc":
            _smsc(phone, text)
        elif provider == "console" and not settings.is_prod:
            print(f"[SMS → {mask_phone(phone)}] {text}")      # код виден в логах: только разработка
        else:
            raise SmsError("SMS-провайдер не настроен")
    except httpx.HTTPStatusError as e:
        raise SmsError(f"{provider}: HTTP {e.response.status_code}") from None   # без URL: в нём может быть ключ
    except httpx.HTTPError:
        raise SmsError(f"{provider}: сеть недоступна") from None
    except (ValueError, KeyError):
        raise SmsError(f"{provider}: неожиданный ответ") from None