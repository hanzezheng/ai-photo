from celery import Celery

from app.core.config import get_settings

settings = get_settings()
celery_app = Celery("yipai", broker=settings.redis_url, backend=settings.redis_url)
celery_app.conf.update(
    task_track_started=True,
    task_serializer="json",
    accept_content=["json"],
    result_serializer="json",
    task_acks_late=True,
)


@celery_app.task(name="compose.run")
def run_compose_task(task_id: str) -> None:
    from app.services.compose import process_compose

    process_compose(task_id)
