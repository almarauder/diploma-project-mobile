import asyncio
from contextlib import asynccontextmanager

from fastapi import Depends, FastAPI
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy import inspect, text

from pathlib import Path
from fastapi.staticfiles import StaticFiles
from app import models, outbox  # noqa: F401  (outbox включает слежение за изменениями)
from app.config import settings
from app.database import Base, engine
from app.routers import (access, animals, auth, chat, export, me, notifications, reference, sync,
                         tasks, telemetry, vet)
from app.security import current_user, require_admin_key
from app.sync_iszh import full_sync


def check_settings():
    problems = []
    if len(settings.JWT_SECRET) < 32:
        problems.append("JWT_SECRET не задан или короче 32 символов")
    if settings.is_prod:
        if settings.SMS_PROVIDER not in ("mobizon", "smsc"):
            problems.append("SMS_PROVIDER должен быть mobizon или smsc")
        if settings.TEST_PHONES:
            problems.append("TEST_PHONES должен быть пустым")
        if not settings.ADMIN_API_KEY:
            problems.append("ADMIN_API_KEY не задан")
        if settings.DEVICE_API_KEY == "change-me":
            problems.append("DEVICE_API_KEY не изменён")
        if not settings.SOURCE_DATABASE_URL:
            problems.append("SOURCE_DATABASE_URL не задан (нужен для проверки ИИН в ИСЖ)")
    if problems:
        raise RuntimeError("Неверные настройки: " + "; ".join(problems))


def verify_schema():
    insp = inspect(engine)
    existing = set(insp.get_table_names())
    problems = []
    for t in Base.metadata.sorted_tables:
        if t.name not in existing:
            problems.append(f"таблица {t.name}")
            continue
        have = {c["name"] for c in insp.get_columns(t.name)}
        problems += [f"{t.name}.{c.name}" for c in t.columns if c.name not in have]
    if problems:
        msg = "В базе не хватает: " + ", ".join(problems) + ". Выполните sql/03_release_v2.sql"
        if settings.is_prod:
            raise RuntimeError(msg)
        print("ВНИМАНИЕ:", msg)
        Base.metadata.create_all(bind=engine)


check_settings()
verify_schema()


async def sync_loop():
    while True:
        await asyncio.sleep(settings.SYNC_INTERVAL_SEC)
        try:
            print("sync:", await asyncio.to_thread(full_sync))
        except Exception as e:
            print("sync failed:", type(e).__name__)


@asynccontextmanager
async def lifespan(app: FastAPI):
    task = None
    if settings.SYNC_INTERVAL_SEC > 0 and settings.SOURCE_DATABASE_URL:
        task = asyncio.create_task(sync_loop())
    yield
    if task:
        task.cancel()


app = FastAPI(
    title="iszh_backend", lifespan=lifespan,
    docs_url="/docs" if settings.ENABLE_DOCS else None,
    redoc_url=None,
    openapi_url="/openapi.json" if settings.ENABLE_DOCS else None,
)

origins = [o.strip() for o in settings.CORS_ORIGINS.split(",") if o.strip()]
if origins:
    app.add_middleware(CORSMiddleware, allow_origins=origins,
                       allow_methods=["*"], allow_headers=["*"])


@app.middleware("http")
async def security_headers(request, call_next):
    response = await call_next(request)
    response.headers["X-Content-Type-Options"] = "nosniff"
    response.headers["Cache-Control"] = "no-store"
    return response

Path("storage/uploads").mkdir(parents=True, exist_ok=True)
app.mount("/uploads", StaticFiles(directory="storage/uploads"), name="uploads")

app.include_router(auth.router)
app.include_router(me.router)
app.include_router(tasks.router)
app.include_router(notifications.router)
app.include_router(chat.router)
app.include_router(reference.router, dependencies=[Depends(current_user)])
app.include_router(animals.router)
app.include_router(vet.router)
app.include_router(telemetry.router)
app.include_router(sync.router, dependencies=[Depends(require_admin_key)])
app.include_router(export.router)
app.include_router(access.router)


@app.get("/health")
def health():
    with engine.connect() as conn:
        conn.execute(text("SELECT 1"))
    return {"status": "ok"}


@app.get("/")
def root():
    return {"service": "iszh_backend"}