import logging
import time

from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.core.db import SessionLocal
from app.core.errors import AppError
from app.models import AiCall, ComposeTask, ImageAsset, Quota, Template
from app.services.layout import build_schemes
from app.services.storage import get_storage
from app.services.vision import Analysis

logger = logging.getLogger("yipai.compose")
CATEGORIES = {"travel", "food", "pet", "daily", "portrait", "festival"}


def charge(db: Session, user_id: str) -> None:
    quota = db.get(Quota, user_id)
    if quota is None or quota.remaining <= 0:
        raise AppError("quota_exceeded", "创作额度已用完", 402)
    quota.remaining -= 1


def enqueue(task_id: str) -> None:
    if get_settings().compose_inline:
        process_compose(task_id)
        return
    from app.worker import run_compose_task

    run_compose_task.delay(task_id)


def process_compose(task_id: str) -> None:
    attempts = max(1, get_settings().compose_attempts)
    last_error: Exception | None = None
    for index in range(attempts):
        try:
            _execute(task_id)
            return
        except Exception as exc:
            last_error = exc
            logger.exception("配图任务失败 id=%s attempt=%s", task_id, index + 1)
            _remember_error(task_id, str(exc))
    _fail(task_id, str(last_error) if last_error else "配图失败")


def _remember_error(task_id: str, message: str) -> None:
    db = SessionLocal()
    try:
        task = db.get(ComposeTask, task_id)
        if task is None:
            return
        task.attempts += 1
        task.error = message[:500]
        db.commit()
    finally:
        db.close()


def _fail(task_id: str, message: str) -> None:
    db = SessionLocal()
    try:
        task = db.get(ComposeTask, task_id)
        if task is None:
            return
        task.status = "failed"
        task.error = message[:500]
        if task.charged and not task.refunded:
            quota = db.get(Quota, task.user_id)
            if quota is not None:
                quota.remaining += 1
            task.refunded = True
        db.commit()
    finally:
        db.close()


def _log(db: Session, task: ComposeTask, provider: str, kind: str, status: str, started: float, detail: str = "") -> None:
    db.add(
        AiCall(
            user_id=task.user_id,
            task_id=task.id,
            provider=provider,
            kind=kind,
            status=status,
            latency_ms=int((time.perf_counter() - started) * 1000),
            cost_cents=0,
            detail=detail[:300] or None,
        )
    )


def _execute(task_id: str) -> None:
    from app.services.vision import get_vision_provider

    db = SessionLocal()
    try:
        task = db.get(ComposeTask, task_id)
        if task is None:
            return
        image = db.get(ImageAsset, task.image_id)
        if image is None:
            raise AppError("image_missing", "找不到原图", 404)
        task.status = "running"
        task.progress = 15
        task.error = None
        db.commit()
        data = get_storage().get(image.storage_key)
        started = time.perf_counter()
        provider = get_vision_provider()
        analysis = provider.analyze(data)
        _log(db, task, analysis.provider, "vision", "succeeded", started)
        if task.category_override in CATEGORIES:
            analysis = Analysis(
                width=analysis.width,
                height=analysis.height,
                brightness=analysis.brightness,
                colors=analysis.colors,
                subject=analysis.subject,
                whitespace=analysis.whitespace,
                whitespace_scores=analysis.whitespace_scores,
                category=task.category_override,
                category_confidence=1,
                category_source="user",
                style_hint=analysis.style_hint,
                provider=analysis.provider,
            )
        template = None
        if task.template_id:
            row = db.get(Template, task.template_id)
            if row is not None:
                template = {"style": row.style, "background": row.background_json, "stickers": row.stickers_json}
        task.progress = 70
        task.analysis_json = analysis.to_dict()
        db.commit()
        schemes = build_schemes(analysis, image.id, template)
        task.schemes_json = schemes
        task.status = "succeeded"
        task.progress = 100
        task.error = None
        db.commit()
    except Exception:
        db.rollback()
        raise
    finally:
        db.close()
