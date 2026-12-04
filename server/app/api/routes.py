from datetime import datetime, timezone
from io import BytesIO

from fastapi import APIRouter, Depends, File, UploadFile
from PIL import Image, UnidentifiedImageError
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.api.deps import get_current_user, get_db
from app.core.config import get_settings
from app.core.errors import AppError
from app.core.security import create_token, verify_password
from app.models import ComposeTask, ExportRecord, Favorite, ImageAsset, Project, Quota, Template, User
from app.schemas import (
    AuthOut,
    ComposeIn,
    ComposeOut,
    ExportIn,
    ExportOut,
    ImageOut,
    LoginIn,
    MeOut,
    ProjectIn,
    ProjectOut,
    TemplateOut,
)
from app.services.compose import CATEGORIES, charge, enqueue
from app.services.storage import get_storage

router = APIRouter(prefix="/api/v1")
_FORMATS = {"JPEG": ("image/jpeg", "jpg"), "PNG": ("image/png", "png"), "WEBP": ("image/webp", "webp")}


def _auth(user: User, db: Session) -> AuthOut:
    quota = db.get(Quota, user.id)
    remaining = quota.remaining if quota else 0
    total = quota.total if quota else 0
    return AuthOut(
        access_token=create_token(user.id),
        user_id=user.id,
        display_name=user.display_name,
        guest=user.is_guest,
        quota_remaining=remaining,
        quota_total=total,
    )


def _me(user: User, db: Session) -> MeOut:
    quota = db.get(Quota, user.id)
    return MeOut(
        user_id=user.id,
        display_name=user.display_name,
        email=user.email,
        guest=user.is_guest,
        quota_remaining=quota.remaining if quota else 0,
        quota_total=quota.total if quota else 0,
    )


def _iso(value: datetime) -> str:
    if value.tzinfo is None:
        value = value.replace(tzinfo=timezone.utc)
    return value.isoformat()


def _task_out(task: ComposeTask) -> ComposeOut:
    return ComposeOut(
        id=task.id,
        status=task.status,
        progress=task.progress,
        error=task.error,
        attempts=task.attempts,
        image_id=task.image_id,
        analysis=task.analysis_json,
        schemes=task.schemes_json,
        created_at=_iso(task.created_at),
    )


@router.get("/health")
def health(db: Session = Depends(get_db)):
    db.execute(select(User).limit(1))
    return {"status": "ok"}


@router.post("/auth/guest", response_model=AuthOut)
def guest(db: Session = Depends(get_db)):
    user = User(display_name="访客", is_guest=True)
    db.add(user)
    db.flush()
    db.add(Quota(user_id=user.id, remaining=20, total=20))
    db.commit()
    db.refresh(user)
    return _auth(user, db)


@router.post("/auth/login", response_model=AuthOut)
def login(body: LoginIn, db: Session = Depends(get_db)):
    user = db.scalar(select(User).where(User.email == body.email.strip().lower()))
    if user is None or not user.password_hash or not verify_password(body.password, user.password_hash):
        raise AppError("invalid_login", "邮箱或密码不正确", 401)
    return _auth(user, db)


@router.get("/me", response_model=MeOut)
def me(user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    return _me(user, db)


@router.post("/images", response_model=ImageOut)
async def upload_image(
    file: UploadFile = File(...),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    settings = get_settings()
    data = await file.read()
    if not data or len(data) > settings.max_upload_bytes:
        raise AppError("file_too_large", "图片不能超过 12MB", 413)
    try:
        image = Image.open(BytesIO(data))
        image.load()
    except (UnidentifiedImageError, OSError) as exc:
        raise AppError("invalid_image", "请上传 JPG、PNG 或 WebP 图片", 400) from exc
    kind = _FORMATS.get(image.format or "")
    if kind is None:
        raise AppError("invalid_image", "请上传 JPG、PNG 或 WebP 图片", 400)
    content_type, ext = kind
    asset = ImageAsset(
        user_id=user.id,
        filename=file.filename or f"photo.{ext}",
        content_type=content_type,
        width=image.width,
        height=image.height,
        storage_key="",
    )
    db.add(asset)
    db.flush()
    key = f"images/{user.id}/{asset.id}.{ext}"
    get_storage().put(key, data, content_type)
    asset.storage_key = key
    db.commit()
    return ImageOut(id=asset.id, width=asset.width, height=asset.height, content_type=asset.content_type)


@router.get("/images/{image_id}/content")
def image_content(image_id: str, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    from fastapi.responses import Response

    asset = db.get(ImageAsset, image_id)
    if asset is None or asset.user_id != user.id:
        raise AppError("not_found", "图片不存在", 404)
    return Response(content=get_storage().get(asset.storage_key), media_type=asset.content_type)


@router.post("/compose-tasks", response_model=ComposeOut)
def create_task(body: ComposeIn, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    if body.category and body.category not in CATEGORIES:
        raise AppError("invalid_category", "不支持的分类", 400)
    image = db.get(ImageAsset, body.image_id)
    if image is None or image.user_id != user.id:
        raise AppError("not_found", "图片不存在", 404)
    if body.template_id and db.get(Template, body.template_id) is None:
        raise AppError("not_found", "模板不存在", 404)
    charge(db, user.id)
    task = ComposeTask(
        user_id=user.id,
        image_id=image.id,
        template_id=body.template_id,
        category_override=body.category,
        status="pending",
        charged=True,
    )
    db.add(task)
    db.commit()
    enqueue(task.id)
    db.refresh(task)
    return _task_out(task)


@router.get("/compose-tasks", response_model=list[ComposeOut])
def list_tasks(user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    rows = db.scalars(select(ComposeTask).where(ComposeTask.user_id == user.id).order_by(ComposeTask.created_at.desc()).limit(50)).all()
    return [_task_out(row) for row in rows]


@router.get("/compose-tasks/{task_id}", response_model=ComposeOut)
def get_task(task_id: str, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    task = db.get(ComposeTask, task_id)
    if task is None or task.user_id != user.id:
        raise AppError("not_found", "任务不存在", 404)
    return _task_out(task)


@router.post("/compose-tasks/{task_id}/retry", response_model=ComposeOut)
def retry_task(task_id: str, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    task = db.get(ComposeTask, task_id)
    if task is None or task.user_id != user.id:
        raise AppError("not_found", "任务不存在", 404)
    if task.status == "running":
        raise AppError("task_running", "任务还在进行", 409)
    if task.status == "succeeded" or task.refunded:
        charge(db, user.id)
        task.charged = True
        task.refunded = False
    task.status = "pending"
    task.progress = 0
    task.error = None
    db.commit()
    enqueue(task.id)
    db.refresh(task)
    return _task_out(task)


@router.get("/templates", response_model=list[TemplateOut])
def templates(category: str | None = None, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    query = select(Template).order_by(Template.sort_order)
    if category:
        query = query.where(Template.category == category)
    rows = db.scalars(query).all()
    favorites = set(db.scalars(select(Favorite.template_id).where(Favorite.user_id == user.id)).all())
    return [
        TemplateOut(
            id=row.id,
            category=row.category,
            name=row.name,
            blurb=row.blurb,
            style=row.style,
            background=list(row.background_json),
            stickers=list(row.stickers_json),
            favorite=row.id in favorites,
        )
        for row in rows
    ]


@router.post("/templates/{template_id}/favorite")
def add_favorite(template_id: str, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    if db.get(Template, template_id) is None:
        raise AppError("not_found", "模板不存在", 404)
    exists = db.scalar(select(Favorite).where(Favorite.user_id == user.id, Favorite.template_id == template_id))
    if exists is None:
        db.add(Favorite(user_id=user.id, template_id=template_id))
        db.commit()
    return {"favorite": True}


@router.delete("/templates/{template_id}/favorite")
def remove_favorite(template_id: str, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    row = db.scalar(select(Favorite).where(Favorite.user_id == user.id, Favorite.template_id == template_id))
    if row is not None:
        db.delete(row)
        db.commit()
    return {"favorite": False}


def _project_out(row: Project) -> ProjectOut:
    return ProjectOut(
        id=row.id,
        title=row.title,
        style=row.style,
        document=row.document_json,
        source_image_id=row.source_image_id,
        task_id=row.task_id,
        updated_at=_iso(row.updated_at),
    )


@router.get("/projects", response_model=list[ProjectOut])
def list_projects(user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    rows = db.scalars(select(Project).where(Project.user_id == user.id).order_by(Project.updated_at.desc()).limit(50)).all()
    return [_project_out(row) for row in rows]


@router.put("/projects/{project_id}", response_model=ProjectOut)
def save_project(project_id: str, body: ProjectIn, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    if "layers" not in body.document or "canvas" not in body.document:
        raise AppError("invalid_document", "编辑文档缺少画布或图层", 400)
    row = db.get(Project, project_id)
    if row is None:
        row = Project(id=project_id, user_id=user.id, title=body.title, document_json=body.document)
        db.add(row)
    elif row.user_id != user.id:
        raise AppError("not_found", "作品不存在", 404)
    row.title = body.title
    row.style = body.style
    row.source_image_id = body.source_image_id
    row.task_id = body.task_id
    row.document_json = body.document
    db.commit()
    db.refresh(row)
    return _project_out(row)


@router.post("/projects/{project_id}/exports", response_model=ExportOut)
async def create_export(
    project_id: str,
    body: ExportIn,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    project = db.get(Project, project_id)
    if project is None or project.user_id != user.id:
        raise AppError("not_found", "作品不存在", 404)
    record = ExportRecord(user_id=user.id, project_id=project.id, width=body.width, height=body.height)
    db.add(record)
    db.commit()
    return ExportOut(id=record.id, project_id=project.id, width=record.width, height=record.height)
