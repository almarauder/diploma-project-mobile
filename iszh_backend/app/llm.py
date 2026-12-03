import httpx
from fastapi import HTTPException

from app.config import settings


def chat(messages: list[dict], tools: list[dict] | None = None) -> dict:
    if not settings.LLM_API_KEY:
        raise HTTPException(503, "ИИ-помощник не настроен")
    body = {"model": settings.LLM_MODEL, "messages": messages, "temperature": 0.2}
    if tools:
        body["tools"] = tools
    try:
        r = httpx.post(
            f"{settings.LLM_BASE_URL.rstrip('/')}/chat/completions",
            headers={"Authorization": f"Bearer {settings.LLM_API_KEY.strip()}"},
            json=body, timeout=60,
        )
        if r.is_error:
            print(f"LLM API error {r.status_code}: {r.text[:500]}")
            raise HTTPException(502, "ИИ-сервис временно недоступен")
        return r.json()["choices"][0]["message"]
    except HTTPException:
        raise
    except (httpx.HTTPError, KeyError, IndexError, ValueError) as e:
        print("LLM error:", repr(e)[:300])
        raise HTTPException(502, "ИИ-сервис временно недоступен")
