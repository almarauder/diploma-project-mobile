from datetime import date, datetime
from typing import Literal
from pydantic import BaseModel, ConfigDict, Field, field_validator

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
    species_id: int | None = Field(None, gt=0)
    breed_id: int | None = Field(None, gt=0)
    gender: Literal["M", "F"] | None = None
    birth_date: date | None = None
    owner_id: int | None = Field(None, gt=0)
    farm_id: int | None = Field(None, gt=0)
    pen_id: int | None = Field(None, gt=0)
    health_status: str | None = None
    weight_kg: float | None = Field(None, gt=0, le=3000)
    status: str | None = None
    notes: str | None = Field(None, max_length=2000)
    color_suit: str | None = None
    mother_inj: str | None = None
    identification_date: date | None = None
    kato_code: str | None = None

    @field_validator(
        "tag_number", "inj_number", "rfid_chip", "name", "photo_url",
        "color_suit", "mother_inj", "kato_code", mode="before"
    )
    @classmethod
    def empty_str_to_none(cls, v):
        if isinstance(v, str) and v.strip() == "":
            return None
        return v

    @field_validator("gender", "health_status", "status", mode="before")
    @classmethod
    def normalize_upper(cls, v):
        if isinstance(v, str):
            v = v.strip().upper()
            return v if v else None
        return v


class AnimalCreate(AnimalBase):
    species_id: int = Field(..., gt=0)
    gender: Literal["M", "F"]
    health_status: str = "HEALTHY"
    status: str = "ACTIVE"


class AnimalUpdate(AnimalBase):
    pass


class AnimalOut(AnimalBase, ORM):
    id: int
    created_at: datetime | None = None


class WeightCreate(BaseModel):
    weight_kg: float = Field(gt=0, le=3000)
    measured_at: datetime | None = None
    method: str | None = Field(None, max_length=50)
    note: str | None = Field(None, max_length=1000)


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
    device_id: str | None = Field(None, max_length=50)
    latitude: float = Field(ge=-90, le=90)
    longitude: float = Field(ge=-180, le=180)
    battery: int | None = Field(None, ge=0, le=100)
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

# ───── вход ─────
class PhoneIn(BaseModel):
    phone: str = Field(min_length=10, max_length=20)


class VerifyIn(PhoneIn):
    code: str = Field(pattern=r"^\d{4}$")


class RegisterIn(BaseModel):
    registration_token: str
    full_name: str = Field(min_length=2, max_length=255)
    iin_bin: str = Field(pattern=r"^\d{12}$")
    consent: bool

class RefreshIn(BaseModel):
    refresh_token: str


class TokensOut(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"
    expires_in: int


class VerifyOut(BaseModel):
    is_new: bool
    tokens: TokensOut | None = None
    registration_token: str | None = None


# ───── чат ─────
class ChatIn(BaseModel):
    conversation_id: int | None = None
    text: str = Field(min_length=1, max_length=1000)


class PendingOut(ORM):
    id: int
    action: str
    summary: str


class ChatOut(BaseModel):
    conversation_id: int
    reply: str
    pending_actions: list[PendingOut] = []


class ConversationOut(ORM):
    id: int
    title: str | None = None
    updated_at: datetime


class MessageOut(ORM):
    id: int
    role: str
    content: str
    created_at: datetime

# ───── задачи и уведомления ─────
TaskKind = Literal["vaccination", "weighing", "inspection", "treatment", "other"]
RemindBefore = Literal["none", "at_time", "15m", "1h", "1d"]
RepeatRule = Literal["none", "daily", "weekly", "monthly", "yearly"]


class TaskCreate(BaseModel):
    title: str = Field(min_length=1, max_length=255)
    kind: TaskKind = "other"
    due_at: datetime
    animal_id: int | None = Field(None, gt=0)
    location: str | None = Field(None, max_length=150)
    remind_before: RemindBefore = "none"
    repeat_rule: RepeatRule = "none"
    note: str | None = Field(None, max_length=1000)

    @field_validator("animal_id", mode="before")
    @classmethod
    def zero_to_none(cls, v):
        return None if v == 0 else v

    @field_validator("location", "note", mode="before")
    @classmethod
    def clean_empty(cls, v):
        if isinstance(v, str) and v.strip() == "":
            return None
        return v.strip() if isinstance(v, str) else v


class TaskUpdate(BaseModel):
    title: str | None = Field(None, min_length=1, max_length=255)
    kind: TaskKind | None = None
    due_at: datetime | None = None
    location: str | None = Field(None, max_length=150)
    remind_before: RemindBefore | None = None
    repeat_rule: RepeatRule | None = None
    note: str | None = Field(None, max_length=1000)


class TaskOut(BaseModel):
    id: str                       # "t-12" (задача) или "v-5" (вакцинация)
    source: str                   # task | vaccination
    kind: str                     # vaccination | weighing | inspection | treatment | other
    title: str
    location: str | None = None
    remind_before: str | None = None
    repeat_rule: str | None = None
    note: str | None = None
    due_at: datetime | None = None
    done_at: datetime | None = None
    status: str                   # upcoming | overdue | done
    animal_id: int | None = None
    animal_label: str | None = None
    can_complete: bool



class NotificationOut(ORM):
    id: int
    kind: str
    title: str
    body: str | None = None
    animal_id: int | None = None
    is_read: bool
    created_at: datetime