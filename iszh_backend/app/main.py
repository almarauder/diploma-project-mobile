import asyncio
from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app import models, outbox  # noqa: F401  (outbox включает слежение за изменениями)
from app.config import settings
from app.database import Base, engine
from app.routers import animals, reference, sync, telemetry, vet
from app.sync_iszh import full_sync

Base.metadata.create_all(bind=engine)


async def sync_loop():
    while True:
        await asyncio.sleep(settings.SYNC_INTERVAL_SEC)
        try:
            print("sync:", await asyncio.to_thread(full_sync))
        except Exception as e:
            print("sync failed:", e)


@asynccontextmanager
async def lifespan(app: FastAPI):
    task = None
    if settings.SYNC_INTERVAL_SEC > 0 and settings.SOURCE_DATABASE_URL:
        task = asyncio.create_task(sync_loop())
    yield
    if task:
        task.cancel()


app = FastAPI(title="iszh_backend", lifespan=lifespan)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],      # для разработки; в проде укажи свои адреса
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(reference.router)
app.include_router(animals.router)
app.include_router(vet.router)
app.include_router(telemetry.router)
app.include_router(sync.router)


@app.get("/")
def root():
    return {"service": "iszh_backend", "docs": "/docs"}