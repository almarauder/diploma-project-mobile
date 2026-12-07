import io
import os
import re
from datetime import date, datetime, timedelta, timezone
from pathlib import Path
from urllib.parse import quote

from fastapi import APIRouter, Depends, HTTPException
from fastapi.responses import FileResponse, StreamingResponse
from fpdf import FPDF
from openpyxl import Workbook
from openpyxl.styles import Font, PatternFill
from sqlalchemy import or_, select
from sqlalchemy.orm import Session

from app import models, schemas
from app.database import get_db
from app.routers.notifications import push_notification
from app.security import accessible_farm_ids, current_user, get_animal_for, is_staff

router = APIRouter(prefix="/export", tags=["export"])

EXPORT_DIR = Path("storage/exports")
EXPORT_DIR.mkdir(parents=True, exist_ok=True)


def _find_cyrillic_font() -> str | None:
    """Ищем стандартный системный шрифт с поддержкой кириллицы (Windows / Linux)."""
    candidates = [
        r"C:\Windows\Fonts\arial.ttf",
        r"C:\Windows\Fonts\segoeui.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf",
    ]
    for p in candidates:
        if os.path.exists(p):
            return p
    return None


def _filter_by_period(items, dt_attr: str, period: str, include_planned: bool = True):
    now = datetime.now(timezone.utc).replace(tzinfo=None)
    cutoff = None
    if period == "4m":
        cutoff = now - timedelta(days=120)
    elif period == "6m":
        cutoff = now - timedelta(days=180)
    elif period == "1y":
        cutoff = now - timedelta(days=365)

    res = []
    for it in items:
        if not include_planned and getattr(it, "status", None) == "planned":
            continue
        dt = getattr(it, dt_attr, None)
        if cutoff and dt:
            dt_naive = dt.replace(tzinfo=None) if isinstance(dt, datetime) else datetime.combine(dt, datetime.min.time())
            if dt_naive < cutoff:
                continue
        res.append(it)
    return res


def _build_pdf_bytes(animal: models.Animal, db: Session, opts: schemas.AnimalExportIn) -> bytes:
    pdf = FPDF()
    pdf.add_page()
    font_path = _find_cyrillic_font()
    if font_path:
        pdf.add_font("SysFont", "", font_path, uni=True)
        pdf.set_font("SysFont", size=14)
    else:
        pdf.set_font("Helvetica", size=12)

    species = db.get(models.Species, animal.species_id).name_ru if animal.species_id else "-"
    breed = db.get(models.Breed, animal.breed_id).name_ru if animal.breed_id else "-"
    farm = db.get(models.Farm, animal.farm_id).name if animal.farm_id else "-"
    tag = animal.inj_number or animal.tag_number or f"ID {animal.id}"

    # Шапка документа
    pdf.set_fill_color(28, 82, 54)
    pdf.set_text_color(255, 255, 255)
    pdf.cell(0, 12, f"  КАРТОЧКА ЖИВОТНОГО · {animal.name or 'Без клички'} ({tag})", ln=True, fill=True)
    pdf.set_text_color(30, 30, 30)
    pdf.ln(4)

    if opts.include_passport:
        pdf.set_font_size(12)
        pdf.cell(0, 8, "1. Паспортные данные (ИСЖ / TortTulik)", ln=True)
        pdf.set_font_size(10)
        rows = [
            ("Номер бирки / ИНЖ", tag),
            ("Вид / Порода", f"{species} · {breed}"),
            ("Пол / Дата рождения", f"{'Самец' if animal.gender == 'M' else 'Самка'} · {animal.birth_date or '-'}"),
            ("Хозяйство", farm),
            ("Масть / Мать (ИНЖ)", f"{animal.color_suit or '-'} · {animal.mother_inj or '-'}"),
            ("Текущий статус здоровья", animal.health_status or "HEALTHY"),
        ]
        for k, v in rows:
            pdf.cell(65, 7, f"{k}:", border=1)
            pdf.cell(0, 7, f" {v}", border=1, ln=True)
        pdf.ln(4)

    if opts.include_health:
        pdf.set_font_size(12)
        pdf.cell(0, 8, "2. Здоровье и вакцинации", ln=True)
        pdf.set_font_size(10)
        vacs = _filter_by_period(animal.vaccinations, "planned_at", opts.period, opts.include_planned)
        if vacs:
            for v in vacs:
                dt_str = (v.done_at or v.planned_at).strftime("%d.%m.%Y") if (v.done_at or v.planned_at) else "-"
                st_ru = "Выполнено" if v.status == "done" else "Запланировано"
                pdf.cell(0, 7, f"• {dt_str} — {v.vaccine_name} [{st_ru}]", ln=True)
        else:
            pdf.cell(0, 7, "Записей о вакцинации за выбранный период нет.", ln=True)
        pdf.ln(4)

    if opts.include_metrics:
        pdf.set_font_size(12)
        pdf.cell(0, 8, "3. Показатели и динамика взвешиваний", ln=True)
        pdf.set_font_size(10)
        weights = sorted(_filter_by_period(animal.weights, "measured_at", opts.period), key=lambda w: w.measured_at, reverse=True)
        if weights:
            for w in weights:
                pdf.cell(45, 7, w.measured_at.strftime("%d.%m.%Y %H:%M"), border=1)
                pdf.cell(35, 7, f"{w.weight_kg} кг", border=1)
                pdf.cell(0, 7, f" {w.method or 'Весы'} {('— ' + w.note) if w.note else ''}", border=1, ln=True)
        else:
            pdf.cell(0, 7, "Записей взвешивания за выбранный период нет.", ln=True)

    pdf.ln(6)
    pdf.set_font_size(8)
    pdf.set_text_color(120, 120, 120)
    pdf.cell(0, 6, f"Сформировано в системе TortTulik · {datetime.now().strftime('%d.%m.%Y %H:%M')}", ln=True)
    return bytes(pdf.output())


def _build_xlsx_bytes(animal: models.Animal, db: Session, opts: schemas.AnimalExportIn) -> bytes:
    wb = Workbook()
    header_fill = PatternFill(start_color="1C5236", end_color="1C5236", fill_type="solid")
    header_font = Font(color="FFFFFF", bold=True)
    tag = animal.inj_number or animal.tag_number or f"ID_{animal.id}"

    ws = wb.active
    ws.title = "Паспорт"
    ws.append(["Поле", "Значение"])
    for cell in ws[1]:
        cell.fill = header_fill
        cell.font = header_font

    if opts.include_passport:
        species = db.get(models.Species, animal.species_id).name_ru if animal.species_id else "-"
        breed = db.get(models.Breed, animal.breed_id).name_ru if animal.breed_id else "-"
        ws.append(["Кличка", animal.name or "-"])
        ws.append(["Бирка / ИНЖ", tag])
        ws.append(["Вид", species])
        ws.append(["Порода", breed])
        ws.append(["Пол", "Самец" if animal.gender == "M" else "Самка"])
        ws.append(["Дата рождения", str(animal.birth_date or "-")])
        ws.append(["Статус здоровья", animal.health_status or "HEALTHY"])

    if opts.include_health:
        ws_h = wb.create_sheet("Здоровье")
        ws_h.append(["Дата", "Мероприятие", "Статус", "Примечание"])
        for cell in ws_h[1]:
            cell.fill = header_fill
            cell.font = header_font
        for v in _filter_by_period(animal.vaccinations, "planned_at", opts.period, opts.include_planned):
            dt = (v.done_at or v.planned_at).strftime("%d.%m.%Y") if (v.done_at or v.planned_at) else "-"
            ws_h.append([dt, v.vaccine_name, v.status, v.note or ""])

    if opts.include_metrics:
        ws_w = wb.create_sheet("Взвешивания")
        ws_w.append(["Дата и время", "Вес (кг)", "Способ", "Заметка"])
        for cell in ws_w[1]:
            cell.fill = header_fill
            cell.font = header_font
        for w in sorted(_filter_by_period(animal.weights, "measured_at", opts.period), key=lambda x: x.measured_at, reverse=True):
            ws_w.append([w.measured_at.strftime("%d.%m.%Y %H:%M"), w.weight_kg, w.method or "Весы", w.note or ""])

    buf = io.BytesIO()
    wb.save(buf)
    return buf.getvalue()


@router.post("/animals/{animal_id}")
def export_animal_card(
    animal_id: int,
    opts: schemas.AnimalExportIn,
    user: models.User = Depends(current_user),
    db: Session = Depends(get_db),
):
    if user.role not in ("owner", "vet", "qa_admin"):
        raise HTTPException(403, "Формировать официальные карточки и выписки может только владелец или ветеринар")

    animal = get_animal_for(db, user, animal_id)

    raw_tag = re.sub(r"[^a-zA-Z0-9_-]", "", str(animal.inj_number or animal.tag_number or animal.id))
    short_tag = raw_tag[-4:] or str(animal.id)
    raw_name = animal.name or "Animal"
    safe_name = re.sub(r"[^a-zA-Zа-яА-ЯёЁ0-9_-]", "_", raw_name)[:40].strip("_") or "Animal"
    today_str = date.today().strftime("%d-%m-%Y")
    file_name = f"{safe_name}_{short_tag}_{today_str}.{opts.format}"

    if opts.format == "pdf":
        content = _build_pdf_bytes(animal, db, opts)
        media_type = "application/pdf"
    else:
        content = _build_xlsx_bytes(animal, db, opts)
        media_type = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"

    # Сохраняем файл в хранилище и в реестр «Документы хозяйства»
    disk_name = f"u{user.id}_{int(datetime.now().timestamp())}_{file_name}"
    saved_path = (EXPORT_DIR / disk_name).resolve()
    if not saved_path.is_relative_to(EXPORT_DIR.resolve()):
        raise HTTPException(400, "Недопустимое имя файла")
    saved_path.write_bytes(content)

    doc = models.FarmDocument(
        user_id=user.id,
        farm_id=animal.farm_id,
        animal_id=animal.id,
        doc_type="animal_card",
        file_format=opts.format,
        title=f"Карточка: {animal.name or short_tag}",
        file_name=saved_path.name,
    )
    db.add(doc)
    push_notification(
        db,
        user_id=user.id,
        kind="document_ready",
        title="Документ сформирован",
        body=file_name,
        animal_id=animal.id,
        dedupe_key=f"doc-{user.id}-{saved_path.name}",
    )
    db.commit()

    encoded_name = quote(file_name)
    return StreamingResponse(
        io.BytesIO(content),
        media_type=media_type,
        headers={
            "Content-Disposition": f"attachment; filename=\"export.{opts.format}\"; filename*=UTF-8''{encoded_name}"
        },
    )


@router.get("/documents", response_model=list[schemas.FarmDocumentOut])
def list_farm_documents(
    farm_id: int | None = None,
    user: models.User = Depends(current_user),
    db: Session = Depends(get_db),
):
    D = models.FarmDocument
    if is_staff(user):
        q = select(D)
    elif user.role == "owner":
        # Владелец видит свои документы и все документы по своим хозяйствам
        q = select(D).where(or_(D.user_id == user.id, D.farm_id.in_(accessible_farm_ids(user))))
    else:
        q = select(D).where(D.user_id == user.id)

    if farm_id:
        q = q.where(D.farm_id == farm_id)
    return db.scalars(q.order_by(D.created_at.desc()).limit(100)).all()


@router.get("/documents/{doc_id}/download")
def download_document(
    doc_id: int,
    user: models.User = Depends(current_user),
    db: Session = Depends(get_db),
):
    doc = db.get(models.FarmDocument, doc_id)
    if not doc:
        raise HTTPException(404, "Документ не найден")

    has_access = is_staff(user) or doc.user_id == user.id
    if not has_access and user.role == "owner" and doc.farm_id:
        owned_farms = set(db.scalars(accessible_farm_ids(user)).all())
        has_access = doc.farm_id in owned_farms

    if not has_access:
        raise HTTPException(404, "Документ не найден")

    safe_disk_name = Path(doc.file_name).name
    file_path = (EXPORT_DIR / safe_disk_name).resolve()
    if not file_path.is_relative_to(EXPORT_DIR.resolve()) or not file_path.exists():
        raise HTTPException(404, "Файл документа не найден на диске")
    return FileResponse(path=file_path, filename=safe_disk_name)