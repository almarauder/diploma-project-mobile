import time

import httpx
from fastapi import HTTPException

from app.config import settings

RETRYABLE_STATUSES = {429, 500, 502, 503, 504}


def chat(messages: list[dict], tools: list[dict] | None = None) -> dict:
    if not settings.LLM_API_KEY:
        raise HTTPException(503, "ИИ-помощник не настроен")

    url = f"{settings.LLM_BASE_URL.rstrip('/')}/chat/completions"
    headers = {"Authorization": f"Bearer {settings.LLM_API_KEY.strip()}"}
    body = {"model": settings.LLM_MODEL, "messages": messages, "temperature": 0.2}
    if tools:
        body["tools"] = tools

    last_status = 502
    for attempt in range(3):
        try:
            r = httpx.post(url, headers=headers, json=body, timeout=60)
            if not r.is_error:
                return r.json()["choices"][0]["message"]

            print(f"LLM API error {r.status_code} (attempt {attempt + 1}/3): {r.text[:500]}")
            if r.status_code in RETRYABLE_STATUSES and attempt < 2:
                last_status = 503 if r.status_code in (429, 503) else 502
                time.sleep(1.5 * (2 ** attempt))
                continue

            raise HTTPException(
                503 if r.status_code in (429, 503) else 502,
                "ИИ-сервис временно перегружен, попробуйте через несколько секунд",
            )
        except HTTPException:
            raise
        except (httpx.TimeoutException, httpx.NetworkError) as e:
            print(f"LLM network error (attempt {attempt + 1}/3):", repr(e)[:300])
            if attempt < 2:
                time.sleep(1.5 * (2 ** attempt))
                continue
            raise HTTPException(503, "ИИ-сервис временно недоступен, попробуйте позже")
        except (httpx.HTTPError, KeyError, IndexError, ValueError) as e:
            print("LLM error:", repr(e)[:300])
            raise HTTPException(last_status, "ИИ-сервис временно недоступен")