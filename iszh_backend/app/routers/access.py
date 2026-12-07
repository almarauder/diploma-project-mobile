import re
from datetime import datetime, timezone

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import or_, select
from sqlalchemy.orm import Session

from app import models, schemas
from app.database import get_db
from app.routers.notifications import push_notification
from app.security import current_user, is_admin

router = APIRouter(prefix="/access", tags=["access & roles"])


def _owned_farm(db: Session, user: models.User, farm_id: int) -> models.Farm:
    farm = db.get(models.Farm, farm_id)
    if not farm:
        raise HTTPException(404, "Хозяйство не найдено")
    if user.role != "qa_admin" and farm.owner_id != user.id:
        raise HTTPException(403, "Управлять персоналом может только владелец хозяйства")
    return farm


# ───── 1. Работники и постоянные частные ветврачи хозяйства ─────
@router.get("/farms/{farm_id}/members", response_model=list[schemas.FarmMemberOut])
def list_farm_members(farm_id: int, user: models.User = Depends(current_user),
                      db: Session = Depends(get_db)):
    _owned_farm(db, user, farm_id)
    rows = db.scalars(
        select(models.FarmMember)
        .where(models.FarmMember.farm_id == farm_id, models.FarmMember.status == "active")
        .order_by(models.FarmMember.id.desc())
    ).all()
    out = []
    for m in rows:
        u = db.get(models.User, m.user_id)
        pen = db.get(models.Pen, m.pen_id) if m.pen_id else None
        item = schemas.FarmMemberOut.model_validate(m)
        item.user_name = u.full_name if u else None
        item.user_phone = u.phone if u else None
        item.pen_name = pen.name if pen else None
        out.append(item)
    return out


@router.post("/farms/{farm_id}/members", response_model=schemas.FarmMemberOut, status_code=201)
def add_farm_member(farm_id: int, data: schemas.FarmMemberAddIn,
                    user: models.User = Depends(current_user), db: Session = Depends(get_db)):
    farm = _owned_farm(db, user, farm_id)
    digits = re.sub(r"\D", "", data.phone_or_iin)
    target = db.scalar(
        select(models.User).where(
            or_(models.User.iin_bin == digits, models.User.phone.ilike(f"%{digits[-10:]}%"))
        )
    )
    if not target:
        raise HTTPException(404, "Пользователь с таким ИИН или телефоном не зарегистрирован")
    if target.id == user.id:
        raise HTTPException(400, "Нельзя добавить самого себя как работника")

    if data.pen_id:
        pen = db.get(models.Pen, data.pen_id)
        if not pen or pen.farm_id != farm.id:
            raise HTTPException(400, "Указанный загон не относится к этому хозяйству")

    existing = db.scalar(
        select(models.FarmMember).where(
            models.FarmMember.farm_id == farm.id, models.FarmMember.user_id == target.id
        )
    )
    if existing:
        existing.member_role = data.member_role
        existing.pen_id = data.pen_id
        existing.status = "active"
        member = existing
    else:
        member = models.FarmMember(
            farm_id=farm.id, user_id=target.id, member_role=data.member_role, pen_id=data.pen_id
        )
        db.add(member)

    if data.member_role == "worker" and target.role not in ("admin", "qa_admin", "vet"):
        target.role = "worker"

    push_notification(
        db, user_id=target.id, kind="system",
        title="Вас добавили в хозяйство",
        body=f"Хозяйство «{farm.name}» · роль: {data.member_role}",
        dedupe_key=f"farm-member-{farm.id}-{target.id}",
    )
    db.commit()
    db.refresh(member)
    out = schemas.FarmMemberOut.model_validate(member)
    out.user_name, out.user_phone = target.full_name, target.phone
    return out


@router.delete("/farms/{farm_id}/members/{member_id}", status_code=204)
def revoke_farm_member(farm_id: int, member_id: int,
                       user: models.User = Depends(current_user), db: Session = Depends(get_db)):
    _owned_farm(db, user, farm_id)
    member = db.get(models.FarmMember, member_id)
    if not member or member.farm_id != farm_id:
        raise HTTPException(404, "Запись не найдена")
    member.status = "revoked"
    db.commit()


# ───── 2. Заявки на вызов ветеринара (owner -> vet) ─────
@router.get("/vets", response_model=list[dict])
def search_vets(kato_code: str | None = None, user: models.User = Depends(current_user),
                db: Session = Depends(get_db)):
    """Список доступных ветеринаров для выбора при вызове."""
    q = select(models.User).where(models.User.role == "vet")
    if kato_code:
        q = q.where(models.User.kato_code == kato_code)
    vets = db.scalars(q.order_by(models.User.full_name)).all()
    return [
        {"id": v.id, "full_name": v.full_name, "phone": v.phone,
         "vet_type": v.vet_type or "private", "kato_code": v.kato_code}
        for v in vets
    ]


@router.get("/vet-requests", response_model=list[schemas.VetRequestOut])
def list_vet_requests(user: models.User = Depends(current_user), db: Session = Depends(get_db)):
    VR = models.VetRequest
    q = select(VR)
    if user.role != "qa_admin":
        q = q.where(or_(VR.owner_id == user.id, VR.vet_id == user.id))
    rows = db.scalars(q.order_by(VR.id.desc())).all()
    result = []
    for r in rows:
        owner = db.get(models.User, r.owner_id)
        vet = db.get(models.User, r.vet_id)
        farm = db.get(models.Farm, r.farm_id) if r.farm_id else None
        animal = db.get(models.Animal, r.animal_id) if r.animal_id else None
        item = schemas.VetRequestOut.model_validate(r)
        item.owner_name = owner.full_name if owner else None
        item.vet_name = vet.full_name if vet else None
        item.farm_name = farm.name if farm else None
        item.animal_label = (animal.name or animal.inj_number or animal.tag_number) if animal else None
        result.append(item)
    return result


@router.post("/vet-requests", response_model=schemas.VetRequestOut, status_code=201)
def create_vet_request(data: schemas.VetRequestCreateIn,
                       user: models.User = Depends(current_user), db: Session = Depends(get_db)):
    if user.role not in ("owner", "qa_admin"):
        raise HTTPException(403, "Вызывать ветеринара может только владелец хозяйства")
    if not data.farm_id and not data.animal_id:
        raise HTTPException(400, "Укажите животное или хозяйство для вызова")

    vet = db.get(models.User, data.vet_id)
    if not vet or vet.role not in ("vet", "qa_admin"):
        raise HTTPException(404, "Указанный пользователь не является ветеринаром")

    farm_id = data.farm_id
    if data.animal_id:
        animal = db.get(models.Animal, data.animal_id)
        if not animal or (user.role != "qa_admin" and animal.owner_id != user.id):
            raise HTTPException(404, "Животное не найдено")
        farm_id = farm_id or animal.farm_id
    elif farm_id:
        _owned_farm(db, user, farm_id)

    req = models.VetRequest(
        owner_id=user.id, vet_id=vet.id, farm_id=farm_id,
        animal_id=data.animal_id, status="pending", note=data.note,
    )
    db.add(req)
    db.flush()
    push_notification(
        db, user_id=vet.id, kind="system",
        title="Новая заявка на вызов ветеринара",
        body=f"От владельца {user.full_name}: {data.note or 'Требуется осмотр'}",
        animal_id=data.animal_id,
        dedupe_key=f"vet-req-{req.id}",
    )
    db.commit()
    db.refresh(req)
    return schemas.VetRequestOut.model_validate(req)


@router.patch("/vet-requests/{req_id}", response_model=schemas.VetRequestOut)
def respond_vet_request(req_id: int, data: schemas.VetRequestRespondIn,
                        user: models.User = Depends(current_user), db: Session = Depends(get_db)):
    req = db.get(models.VetRequest, req_id)
    if not req:
        raise HTTPException(404, "Заявка не найдена")
    if user.role != "qa_admin" and user.id not in (req.vet_id, req.owner_id):
        raise HTTPException(403, "Нет доступа к этой заявке")
    if data.status in ("accepted", "rejected") and user.role != "qa_admin" and user.id != req.vet_id:
        raise HTTPException(403, "Принять или отклонить заявку может только назначенный ветеринар")

    req.status = data.status
    req.updated_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(req)
    return schemas.VetRequestOut.model_validate(req)


# ───── 3. Закрепление госветврачей (state) за участками КАТО ─────
@router.post("/vet-kato", status_code=201)
def assign_vet_kato(data: schemas.VetKatoAssignIn,
                    user: models.User = Depends(current_user), db: Session = Depends(get_db)):
    if not is_admin(user):
        raise HTTPException(403, "Назначать участки КАТО может только администратор")
    vet = db.get(models.User, data.vet_id)
    if not vet or vet.role != "vet":
        raise HTTPException(400, "Пользователь должен иметь роль vet")
    if not db.get(models.Kato, data.kato_code):
        raise HTTPException(404, "Код КАТО не найден")

    vet.vet_type = "state"
    exists = db.scalar(
        select(models.VetKatoAssignment).where(
            models.VetKatoAssignment.vet_id == vet.id,
            models.VetKatoAssignment.kato_code == data.kato_code,
        )
    )
    if not exists:
        db.add(models.VetKatoAssignment(vet_id=vet.id, kato_code=data.kato_code))
    db.commit()
    return {"status": "ok", "vet_id": vet.id, "vet_type": "state", "kato_code": data.kato_code}