from datetime import date, datetime

from sqlalchemy import (
    CHAR, BigInteger, Date, DateTime, ForeignKey, Integer, Numeric,
    SmallInteger, String, Text, func,
)
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.database import Base


# ───────── Справочники и общие таблицы ─────────
class Kato(Base):
    __tablename__ = "kato"

    code: Mapped[str] = mapped_column(String(20), primary_key=True)
    name_ru: Mapped[str] = mapped_column(String(255))
    parent_code: Mapped[str | None] = mapped_column(ForeignKey("kato.code"))


class Species(Base):
    __tablename__ = "species"

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    code: Mapped[str | None] = mapped_column(String(50), unique=True)
    name_ru: Mapped[str] = mapped_column(String(100))


class Breed(Base):
    __tablename__ = "breeds"

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    species_id: Mapped[int] = mapped_column(ForeignKey("species.id"))
    name_ru: Mapped[str] = mapped_column(String(100))


class User(Base):
    __tablename__ = "users"

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    iin_bin: Mapped[str] = mapped_column(String(12), unique=True)
    full_name: Mapped[str] = mapped_column(String(255))
    phone: Mapped[str | None] = mapped_column(String(30))
    role: Mapped[str | None] = mapped_column(String(30))
    kato_code: Mapped[str | None] = mapped_column(ForeignKey("kato.code"))
    iszh_id: Mapped[str | None] = mapped_column(UUID(as_uuid=False), unique=True)


class Farm(Base):
    __tablename__ = "farms"

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    name: Mapped[str] = mapped_column(String(255))
    owner_id: Mapped[int | None] = mapped_column(ForeignKey("users.id"))
    kato_code: Mapped[str | None] = mapped_column(ForeignKey("kato.code"))


class Pen(Base):
    __tablename__ = "pens"

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    farm_id: Mapped[int] = mapped_column(ForeignKey("farms.id"))
    name: Mapped[str] = mapped_column(String(100))


# ───────── routers/animals.py ─────────
class Animal(Base):
    __tablename__ = "animals"

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    tag_number: Mapped[str | None] = mapped_column(String(50))
    inj_number: Mapped[str | None] = mapped_column(String(50), unique=True)
    rfid_chip: Mapped[str | None] = mapped_column(String(50), unique=True)
    name: Mapped[str | None] = mapped_column(String(100))
    photo_url: Mapped[str | None] = mapped_column(Text)
    species_id: Mapped[int | None] = mapped_column(ForeignKey("species.id"))
    breed_id: Mapped[int | None] = mapped_column(ForeignKey("breeds.id"))
    gender: Mapped[str | None] = mapped_column(CHAR(1))
    birth_date: Mapped[date | None] = mapped_column(Date)
    owner_id: Mapped[int | None] = mapped_column(ForeignKey("users.id"))
    farm_id: Mapped[int | None] = mapped_column(ForeignKey("farms.id"))
    pen_id: Mapped[int | None] = mapped_column(ForeignKey("pens.id"))
    health_status: Mapped[str | None] = mapped_column(String(50))
    status: Mapped[str | None] = mapped_column(String(50))
    notes: Mapped[str | None] = mapped_column(Text)
    created_at: Mapped[datetime] = mapped_column(DateTime, server_default=func.now())

    # поля из ИСЖ
    iszh_id: Mapped[str | None] = mapped_column(UUID(as_uuid=False), unique=True)
    color_suit: Mapped[str | None] = mapped_column(String(50))
    mother_inj: Mapped[str | None] = mapped_column(String(50))
    identification_date: Mapped[date | None] = mapped_column(Date)
    kato_code: Mapped[str | None] = mapped_column(ForeignKey("kato.code"))

    weights = relationship("WeightHistory", cascade="all, delete-orphan")
    movements = relationship("Movement", cascade="all, delete-orphan")
    vaccinations = relationship("Vaccination", cascade="all, delete-orphan")
    inspections = relationship("Inspection", cascade="all, delete-orphan")
    telemetry = relationship("Telemetry", cascade="all, delete-orphan")


class WeightHistory(Base):
    __tablename__ = "weight_history"

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    animal_id: Mapped[int] = mapped_column(ForeignKey("animals.id"))
    weight_kg: Mapped[float] = mapped_column(Numeric(7, 2, asdecimal=False))
    measured_at: Mapped[datetime] = mapped_column(DateTime, server_default=func.now())
    method: Mapped[str | None] = mapped_column(String(50))
    note: Mapped[str | None] = mapped_column(Text)


class Movement(Base):
    __tablename__ = "movements"

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    animal_id: Mapped[int] = mapped_column(ForeignKey("animals.id"))
    from_owner_id: Mapped[int | None] = mapped_column(ForeignKey("users.id"))
    to_owner_id: Mapped[int | None] = mapped_column(ForeignKey("users.id"))
    from_kato: Mapped[str | None] = mapped_column(ForeignKey("kato.code"))
    to_kato: Mapped[str | None] = mapped_column(ForeignKey("kato.code"))
    movement_date: Mapped[datetime] = mapped_column(DateTime, server_default=func.now())

    iszh_id: Mapped[str | None] = mapped_column(UUID(as_uuid=False), unique=True)
    vet_certificate: Mapped[str | None] = mapped_column(String(100))


# ───────── routers/vet.py ─────────
class Vaccination(Base):
    __tablename__ = "vaccinations"

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    animal_id: Mapped[int] = mapped_column(ForeignKey("animals.id"))
    vaccine_name: Mapped[str] = mapped_column(String(255))
    vet_id: Mapped[int | None] = mapped_column(ForeignKey("users.id"))
    planned_at: Mapped[datetime | None] = mapped_column(DateTime)
    done_at: Mapped[datetime | None] = mapped_column(DateTime)
    status: Mapped[str | None] = mapped_column(String(30), default="planned")
    note: Mapped[str | None] = mapped_column(Text)

    iszh_id: Mapped[str | None] = mapped_column(UUID(as_uuid=False), unique=True)
    certificate_num: Mapped[str | None] = mapped_column(String(100))


class Inspection(Base):
    __tablename__ = "inspections"

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    animal_id: Mapped[int] = mapped_column(ForeignKey("animals.id"))
    inspector_id: Mapped[int | None] = mapped_column(ForeignKey("users.id"))
    inspected_at: Mapped[date] = mapped_column(Date, server_default=func.current_date())
    title: Mapped[str] = mapped_column(String(255))
    result: Mapped[str | None] = mapped_column(String(100))
    note: Mapped[str | None] = mapped_column(Text)


# ───────── routers/telemetry.py ─────────
class Telemetry(Base):
    __tablename__ = "telemetry"

    id: Mapped[int] = mapped_column(BigInteger, primary_key=True, autoincrement=True)
    animal_id: Mapped[int] = mapped_column(ForeignKey("animals.id"), index=True)
    device_id: Mapped[str | None] = mapped_column(String(50))
    latitude: Mapped[float] = mapped_column(Numeric(9, 6, asdecimal=False))
    longitude: Mapped[float] = mapped_column(Numeric(9, 6, asdecimal=False))
    battery: Mapped[int | None] = mapped_column(SmallInteger)
    recorded_at: Mapped[datetime] = mapped_column(
        DateTime, server_default=func.now(), index=True
    )


# ───────── очередь отправки в ИСЖ ─────────
class IszhOutbox(Base):
    __tablename__ = "iszh_outbox"

    id: Mapped[int] = mapped_column(BigInteger, primary_key=True, autoincrement=True)
    entity: Mapped[str] = mapped_column(String(20))      # animal / owner / movement / vet_event
    entity_id: Mapped[int] = mapped_column(Integer)
    # pending / done / waiting / skipped / error
    status: Mapped[str] = mapped_column(String(10), default="pending",
                                        server_default="pending", index=True)
    attempts: Mapped[int] = mapped_column(Integer, default=0, server_default="0")
    last_error: Mapped[str | None] = mapped_column(Text)
    created_at: Mapped[datetime] = mapped_column(DateTime, server_default=func.now())
    done_at: Mapped[datetime | None] = mapped_column(DateTime)