from datetime import date, datetime

from pydantic import BaseModel, ConfigDict


class ORM(BaseModel):
    model_config = ConfigDict(from_attributes=True)


# ───── справочники ─────
class SpeciesOut(ORM):
    id: int
    name_ru: str


class BreedOut(ORM):
    id: int
    species_id: int
    name_ru: str


class KatoOut(ORM):
    code: str
    name_ru: str
    parent_code: str | None = None


class FarmOut(ORM):
    id: int
    name: str
    owner_id: int | None = None
    kato_code: str | None = None


class PenOut(ORM):
    id: int
    farm_id: int
    name: str


# ───── animals ─────
class AnimalBase(BaseModel):
    tag_number: str | None = None
    inj_number: str | None = None
    rfid_chip: str | None = None
    name: str | None = None
    photo_url: str | None = None
    species_id: int | None = None
    breed_id: int | None = None
    gender: str | None = None
    birth_date: date | None = None
    owner_id: int | None = None
    farm_id: int | None = None
    pen_id: int | None = None
    health_status: str | None = None
    status: str | None = None
    notes: str | None = None
    color_suit: str | None = None
    mother_inj: str | None = None
    identification_date: date | None = None
    kato_code: str | None = None


class AnimalCreate(AnimalBase):
    pass


class AnimalUpdate(AnimalBase):
    pass


class AnimalOut(AnimalBase, ORM):
    id: int
    created_at: datetime | None = None


class WeightCreate(BaseModel):
    weight_kg: float
    measured_at: datetime | None = None
    method: str | None = None
    note: str | None = None


class WeightOut(WeightCreate, ORM):
    id: int
    animal_id: int
    measured_at: datetime


class MovementCreate(BaseModel):
    from_owner_id: int | None = None
    to_owner_id: int | None = None
    from_kato: str | None = None
    to_kato: str | None = None
    vet_certificate: str | None = None
    movement_date: datetime | None = None


class MovementOut(MovementCreate, ORM):
    id: int
    animal_id: int
    movement_date: datetime


# ───── vet ─────
class VaccinationCreate(BaseModel):
    animal_id: int
    vaccine_name: str
    vet_id: int | None = None
    planned_at: datetime | None = None
    done_at: datetime | None = None
    status: str | None = "planned"
    note: str | None = None
    certificate_num: str | None = None


class VaccinationUpdate(BaseModel):
    vaccine_name: str | None = None
    vet_id: int | None = None
    planned_at: datetime | None = None
    done_at: datetime | None = None
    status: str | None = None
    note: str | None = None
    certificate_num: str | None = None


class VaccinationOut(VaccinationCreate, ORM):
    id: int


class InspectionCreate(BaseModel):
    animal_id: int
    inspector_id: int | None = None
    inspected_at: date | None = None
    title: str
    result: str | None = None
    note: str | None = None


class InspectionOut(InspectionCreate, ORM):
    id: int
    inspected_at: date


# ───── telemetry ─────
class TelemetryCreate(BaseModel):
    animal_id: int
    device_id: str | None = None
    latitude: float
    longitude: float
    battery: int | None = None
    recorded_at: datetime | None = None


class TelemetryOut(TelemetryCreate, ORM):
    id: int
    recorded_at: datetime


# ───── карточка животного для приложения ─────
class AnimalCard(AnimalOut):
    species_name: str | None = None
    breed_name: str | None = None
    owner_name: str | None = None
    owner_phone: str | None = None
    farm_name: str | None = None
    pen_name: str | None = None
    last_weight_kg: float | None = None
    weights: list[WeightOut] = []
    movements: list[MovementOut] = []
    vaccinations: list[VaccinationOut] = []
    inspections: list[InspectionOut] = []
    last_gps: TelemetryOut | None = None