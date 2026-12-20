"""
Вложения в чате ИИ-агента: POST /chat/messages/upload (multipart/form-data).

Принимает до 5 файлов (jpg, png, webp, pdf, docx, xlsx, txt, csv), каждый до 10 МБ.
Из документов достаёт текст, изображения передаёт модели как картинки,
после чего вызывает ту же логику, что и обычное сообщение чата.

Зависимости:  pip install python-multipart pypdf python-docx openpyxl

ВАЖНО: модуль не знает ваш код. Места, которые нужно подставить, помечены «ПОДКЛЮЧИТЬ».
"""
from __future__ import annotations

import base64
import csv
import io
from dataclasses import dataclass
from typing import Annotated

from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile

# ── ПОДКЛЮЧИТЬ: ваши зависимости (текущий пользователь, сессия БД, логика чата) ──
# from app.api.deps import get_current_user, get_db
# from app.services.chat import handle_chat_message
# ──────────────────────────────────────────────────────────────────────────────

router = APIRouter(prefix="/chat", tags=["chat"])

MAX_FILES = 5
MAX_BYTES = 10 * 1024 * 1024  # 10 МБ на файл
MAX_CHARS_PER_FILE = 12_000  # сколько символов текста берём из одного документа
MAX_CHARS_TOTAL = 30_000  # и со всех файлов вместе
MAX_ROWS = 200  # строк таблицы на лист

IMAGE_TYPES = {"jpg": "image/jpeg", "jpeg": "image/jpeg", "png": "image/png", "webp": "image/webp"}
DOC_TYPES = {"pdf", "docx", "xlsx", "txt", "csv"}
ALLOWED = set(IMAGE_TYPES) | DOC_TYPES


@dataclass
class Attachment:
    name: str
    kind: str  # "image" | "document"
    text: str = ""  # для документов — извлечённый текст
    media_type: str = ""  # для изображений
    data_b64: str = ""  # для изображений — содержимое в base64


def _ext(filename: str) -> str:
    return filename.rsplit(".", 1)[-1].lower() if "." in filename else ""


def _decode_text(data: bytes) -> str:
    for enc in ("utf-8-sig", "cp1251"):
        try:
            return data.decode(enc)
        except UnicodeDecodeError:
            continue
    return data.decode("utf-8", errors="replace")


def _pdf_text(data: bytes) -> str:
    from pypdf import PdfReader

    reader = PdfReader(io.BytesIO(data))
    parts: list[str] = []
    for page in reader.pages:
        parts.append(page.extract_text() or "")
        if sum(len(p) for p in parts) > MAX_CHARS_PER_FILE:
            break
    return "\n".join(parts)


def _docx_text(data: bytes) -> str:
    from docx import Document

    doc = Document(io.BytesIO(data))
    lines = [p.text for p in doc.paragraphs if p.text.strip()]
    for table in doc.tables:
        for row in table.rows:
            lines.append(" | ".join(cell.text.strip() for cell in row.cells))
    return "\n".join(lines)


def _xlsx_text(data: bytes) -> str:
    from openpyxl import load_workbook

    wb = load_workbook(io.BytesIO(data), read_only=True, data_only=True)
    lines: list[str] = []
    for ws in wb.worksheets:
        lines.append(f"# Лист: {ws.title}")
        for i, row in enumerate(ws.iter_rows(values_only=True)):
            if i >= MAX_ROWS:
                lines.append("… (остальные строки пропущены)")
                break
            if any(c is not None for c in row):
                lines.append(" | ".join("" if c is None else str(c) for c in row))
    return "\n".join(lines)


def _csv_text(data: bytes) -> str:
    text = _decode_text(data)
    rows = list(csv.reader(io.StringIO(text), delimiter=";" if text.count(";") > text.count(",") else ","))
    lines = [" | ".join(r) for r in rows[:MAX_ROWS]]
    if len(rows) > MAX_ROWS:
        lines.append("… (остальные строки пропущены)")
    return "\n".join(lines)


def parse_attachment(name: str, data: bytes) -> Attachment:
    ext = _ext(name)
    if ext not in ALLOWED:
        raise HTTPException(415, f"Файл «{name}»: формат .{ext or '?'} не поддерживается.")
    if len(data) > MAX_BYTES:
        raise HTTPException(413, f"Файл «{name}» больше {MAX_BYTES // (1024 * 1024)} МБ.")

    if ext in IMAGE_TYPES:
        return Attachment(
            name=name,
            kind="image",
            media_type=IMAGE_TYPES[ext],
            data_b64=base64.b64encode(data).decode("ascii"),
        )

    try:
        if ext == "pdf":
            text = _pdf_text(data)
        elif ext == "docx":
            text = _docx_text(data)
        elif ext == "xlsx":
            text = _xlsx_text(data)
        elif ext == "csv":
            text = _csv_text(data)
        else:  # txt
            text = _decode_text(data)
    except Exception:  # повреждённый или защищённый паролем файл
        raise HTTPException(422, f"Не удалось прочитать файл «{name}». Проверьте, что он не повреждён.")

    text = text.strip()
    if not text:
        raise HTTPException(
            422, f"В файле «{name}» нет текста (возможно, это скан). Прикрепите его как фото."
        )
    return Attachment(name=name, kind="document", text=text[:MAX_CHARS_PER_FILE])


def build_prompt(user_text: str, attachments: list[Attachment]) -> str:
    """Текст запроса к модели: вопрос пользователя + содержимое документов."""
    parts = [user_text.strip() or "Посмотри вложения и скажи, что в них важно для моего хозяйства."]

    budget = MAX_CHARS_TOTAL
    for a in attachments:
        if a.kind == "image":
            parts.append(f"\n[Прикреплено изображение: {a.name}]")
        else:
            chunk = a.text[:budget]
            budget -= len(chunk)
            parts.append(f"\n--- Файл «{a.name}» ---\n{chunk}")
            if budget <= 0:
                parts.append("\n(остальные файлы не поместились, спросите про них отдельно)")
                break
    return "\n".join(parts)


def stored_text(user_text: str, attachments: list[Attachment]) -> str:
    """Что сохраняем в истории диалога: сам вопрос и список файлов (без их содержимого)."""
    names = ", ".join(a.name for a in attachments)
    base = user_text.strip()
    note = f"[Прикреплено: {names}]"
    return f"{base}\n{note}" if base else note


@router.post("/messages/upload")
async def send_message_with_files(
    text: Annotated[str, Form()] = "",
    conversation_id: Annotated[int | None, Form()] = None,
    files: Annotated[list[UploadFile], File()] = [],
    # ── ПОДКЛЮЧИТЬ: ваши зависимости ──
    # user=Depends(get_current_user),
    # db=Depends(get_db),
):
    if not files:
        raise HTTPException(400, "Файлы не переданы.")
    if len(files) > MAX_FILES:
        raise HTTPException(400, f"Можно прикрепить не больше {MAX_FILES} файлов.")
    if len(text) > 1000:
        raise HTTPException(400, "Сообщение длиннее 1000 символов.")

    attachments: list[Attachment] = []
    for f in files:
        data = await f.read()
        attachments.append(parse_attachment(f.filename or "file", data))

    prompt = build_prompt(text, attachments)
    images = [
        {"media_type": a.media_type, "data_b64": a.data_b64, "name": a.name}
        for a in attachments
        if a.kind == "image"
    ]

    # ── ПОДКЛЮЧИТЬ: вызвать ту же логику, что в POST /chat/messages ──
    # Нужно, чтобы функция принимала: текст для модели (prompt), текст для истории
    # (stored_text(text, attachments)), список картинок (images) и conversation_id,
    # а возвращала то же, что отдаёт /chat/messages:
    #   {"conversation_id": int, "reply": str, "pending_actions": [...]}
    #
    # result = await handle_chat_message(
    #     db=db,
    #     user=user,
    #     conversation_id=conversation_id,
    #     text_for_model=prompt,
    #     text_for_history=stored_text(text, attachments),
    #     images=images,
    # )
    # return result
    raise HTTPException(501, "Серверная часть вложений ещё не подключена к логике чата.")
