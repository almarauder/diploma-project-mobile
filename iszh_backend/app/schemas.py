import re
from datetime import date, datetime
from typing import Literal
from pydantic import BaseModel, ConfigDict, Field, field_validator

class ORM(BaseModel):
    model_config = ConfigDict(from_attributes=True)


# ───── справочники и хозяйства ─────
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


class FarmCreate(BaseModel):
    name: str = Field(min_length=2, max_length=255)
    farm_type: str = Field(default="Крестьянское хозяйство", max_length=100)
    kato_code: str | None = None
    address_note: str | None = Field(None, max_length=500)


class FarmUpdate(BaseModel):
    name: str | None = Field(None, min_length=2, max_length=255)
    farm_type: str | None = Field(None, max_length=100)
    kato_code: str | None = None
    address_note: str | None = Field(None, max_length=500)


class FarmOut(ORM):
    id: int
    name: str
    farm_type: str | None = None
    address_note: str | None = None
    owner_id: int | None = None
    kato_code: str | None = None
    region_name: str | None = None
    animals_count: int = 0


class SpeciesBreakdownItem(BaseModel):
    species_id: int | None = None
    species_name: str
    count: int
    percent: float


class FarmPassportOut(FarmOut):
    pens_count: int = 0
    documents_count: int = 0
    species_breakdown: list[SpeciesBreakdownItem] = []


class PenCreate(BaseModel):
    farm_id: int = Field(..., gt=0)
    name: str = Field(min_length=1, max_length=100)
    pen_type: Literal["pen", "pasture", "barn"] = "pen"
    capacity: int | None = Field(None, gt=0)


class PenUpdate(BaseModel):
    name: str | None = Field(None, min_length=1, max_length=100)
    pen_type: Literal["pen", "pasture", "barn"] | None = None
    capacity: int | None = Field(None, gt=0)


class PenOut(ORM):
    id: int
    farm_id: int
    farm_name: str | None = None
    name: str
    pen_type: str | None = "pen"
    capacity: int | None = None
    animals_count: int = 0


class PlaceSuggestionOut(BaseModel):
    label: str       # например: "Загон №3 · КХ «Береке»"
    pen_id: int
    farm_id: int
    pen_type: str | None = None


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

    @field_validator("gender", "health_status", "status", mode="before")
    @classmethod
    def normalize_upper(cls, v):
        if isinstance(v, str):
            v = v.strip().upper()
            return v if v else None
        return v


class _AnimalTagValidator(BaseModel):
    @field_validator("tag_number", "inj_number", mode="before")
    @classmethod
    def normalize_kz_tag(cls, v):
        if not isinstance(v, str):
            return v
        cleaned = re.sub(r"\s+", "", v).upper()
        if not cleaned:
            return None
        # Если ввели 10 цифр без префикса KZ (например 0200000001), аккуратно дополняем
        if re.fullmatch(r"\d{10}", cleaned):
            cleaned = f"KZ{cleaned}"
        # Строгая проверка стандарта ИСЖ: KZ + 10 символов либо старый формат KZA + 10 цифр
        if not re.fullmatch(r"KZ(?:[A-Z0-9]{10}|A\d{10})", cleaned):
            raise ValueError("Номер бирки должен соответствовать формату KZ 00 0000 0000 (KZ и 10 символов)")
        return cleaned


class AnimalCreate(AnimalBase, _AnimalTagValidator):
    species_id: int = Field(..., gt=0)
    gender: Literal["M", "F"]
    health_status: str = "HEALTHY"
    status: str = "ACTIVE"


class AnimalUpdate(AnimalBase, _AnimalTagValidator):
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


# В RegisterIn обнови поле role и добавь vet_type:
class RegisterIn(BaseModel):
    registration_token: str
    full_name: str = Field(min_length=2, max_length=255)
    iin_bin: str = Field(pattern=r"^\d{12}$")
    consent: bool
    role: Literal["owner", "worker", "vet"] = "owner"
    vet_type: Literal["private", "state"] | None = "private"
    farm_name: str | None = Field(None, min_length=2, max_length=255)
    kato_code: str | None = None

class MeUpdate(BaseModel):
    full_name: str | None = Field(None, min_length=2, max_length=255)
    email: str | None = Field(None, max_length=255)
    birth_date: date | None = None
    kato_code: str | None = None
    avatar_url: str | None = None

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
    is_archived: bool = False
    updated_at: datetime

class ConversationUpdate(BaseModel):
    title: str | None = Field(None, min_length=1, max_length=120)
    is_archived: bool | None = None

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


# ───── аналитика веса ─────
class WeightAnalyticsOut(BaseModel):
    current_weight: float | None = None
    previous_weight: float | None = None
    delta_kg: float | None = None
    delta_percent: float | None = None
    records_count: int = 0
    history: list[WeightOut] = []


# ───── обновление AnimalCard (замени существующий класс AnimalCard) ─────
class AnimalCard(AnimalOut):
    species_name: str | None = None
    breed_name: str | None = None
    owner_name: str | None = None
    owner_phone: str | None = None
    farm_name: str | None = None
    pen_name: str | None = None
    last_weight_kg: float | None = None
    weight_delta_kg: float | None = None
    weight_delta_percent: float | None = None
    last_round_checked_at: datetime | None = None
    last_round_status: str | None = None
    next_vaccination: VaccinationOut | None = None
    next_vaccination_vet_name: str | None = None
    weights: list[WeightOut] = []
    movements: list[MovementOut] = []
    vaccinations: list[VaccinationOut] = []
    inspections: list[InspectionOut] = []
    last_gps: TelemetryOut | None = None


# ───── обход стада (Herd Rounds) ─────
class RoundStartIn(BaseModel):
    farm_id: int | None = Field(None, gt=0)


class RoundScanIn(BaseModel):
    animal_id: int | None = Field(None, gt=0)
    tag_code: str | None = None
    status: Literal["ok", "needs_inspection"] = "ok"
    note: str | None = Field(None, max_length=500)


class RoundAnimalItemOut(BaseModel):
    animal_id: int
    name: str | None = None
    tag_number: str | None = None
    inj_number: str | None = None
    species_name: str | None = None
    age_label: str | None = None
    round_status: str  # ok | needs_inspection | pending
    note: str | None = None
    scanned_at: datetime | None = None


class RoundSummaryOut(BaseModel):
    id: int
    farm_id: int | None = None
    status: str
    total_target: int
    checked_count: int
    ok_count: int
    needs_inspection_count: int
    remaining_count: int
    progress_percent: int
    started_at: datetime
    finished_at: datetime | None = None
    recent_items: list[RoundAnimalItemOut] = []
    checklist: list[RoundAnimalItemOut] = []


# ───── экспорт карточки и документы ─────
class AnimalExportIn(BaseModel):
    format: Literal["pdf", "xlsx"] = "pdf"
    include_passport: bool = True
    include_health: bool = True
    include_metrics: bool = True
    period: Literal["all", "1y", "6m", "4m"] = "all"
    include_planned: bool = True


class FarmDocumentOut(ORM):
    id: int
    farm_id: int | None = None
    animal_id: int | None = None
    doc_type: str
    file_format: str
    title: str
    file_name: str
    created_at: datetime

class FarmMemberAddIn(BaseModel):
    phone_or_iin: str = Field(min_length=10, max_length=20)
    member_role: Literal["worker", "private_vet"] = "worker"
    pen_id: int | None = Field(None, gt=0)

class FarmMemberOut(ORM):
    id: int
    farm_id: int
    user_id: int
    user_name: str | None = None
    user_phone: str | None = None
    member_role: str
    pen_id: int | None = None
    pen_name: str | None = None
    status: str
    created_at: datetime

class VetRequestCreateIn(BaseModel):
    vet_id: int = Field(..., gt=0)
    farm_id: int | None = Field(None, gt=0)
    animal_id: int | None = Field(None, gt=0)
    note: str | None = Field(None, max_length=1000)

class VetRequestRespondIn(BaseModel):
    status: Literal["accepted", "rejected", "completed"]

class VetRequestOut(ORM):
    id: int
    owner_id: int
    owner_name: str | None = None
    vet_id: int
    vet_name: str | None = None
    farm_id: int | None = None
    farm_name: str | None = None
    animal_id: int | None = None
    animal_label: str | None = None
    status: str
    note: str | None = None
    created_at: datetime

class VetKatoAssignIn(BaseModel):
    vet_id: int = Field(..., gt=0)
    kato_code: str = Field(min_length=9, max_length=20)