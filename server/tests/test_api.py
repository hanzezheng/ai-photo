from io import BytesIO

from PIL import Image

from app.worker import celery_app


def _png() -> bytes:
    image = Image.new("RGB", (240, 300), (246, 241, 235))
    buffer = BytesIO()
    image.save(buffer, format="PNG")
    return buffer.getvalue()


def test_guest_compose_project_and_export(client, auth_header):
    upload = client.post("/api/v1/images", files={"file": ("a.png", _png(), "image/png")}, headers=auth_header)
    assert upload.status_code == 200, upload.text
    image_id = upload.json()["id"]
    created = client.post("/api/v1/compose-tasks", json={"imageId": image_id, "category": "travel"}, headers=auth_header)
    assert created.status_code == 200, created.text
    body = created.json()
    assert body["status"] == "succeeded"
    assert body["progress"] == 100
    assert len(body["schemes"]) == 3
    assert body["analysis"]["category"] == "travel"
    assert body["analysis"]["categorySource"] == "user"
    me = client.get("/api/v1/me", headers=auth_header)
    assert me.json()["quotaRemaining"] == 19

    other = client.post("/api/v1/auth/guest")
    other_header = {"Authorization": f"Bearer {other.json()['accessToken']}"}
    hidden = client.get(f"/api/v1/compose-tasks/{body['id']}", headers=other_header)
    assert hidden.status_code == 404

    project_id = "project-1"
    saved = client.put(
        f"/api/v1/projects/{project_id}",
        json={"title": "旅途", "style": "minimal", "document": body["schemes"][0], "sourceImageId": image_id, "taskId": body["id"]},
        headers=auth_header,
    )
    assert saved.status_code == 200, saved.text
    exported = client.post(f"/api/v1/projects/{project_id}/exports", json={"width": 1080, "height": 1350}, headers=auth_header)
    assert exported.status_code == 200
    listed = client.get("/api/v1/projects", headers=auth_header)
    assert listed.status_code == 200
    assert listed.json()[0]["id"] == project_id
    assert listed.json()[0]["title"] == "旅途"
    assert listed.json()[0]["sourceImageId"] == image_id
    assert client.get("/api/v1/projects", headers=other_header).json() == []
    content = client.get(f"/api/v1/images/{image_id}/content", headers=auth_header)
    assert content.status_code == 200
    assert content.content.startswith(b"\x89PNG")
    tasks = client.get("/api/v1/compose-tasks", headers=auth_header)
    assert tasks.status_code == 200
    assert tasks.json()[0]["id"] == body["id"]
    assert tasks.json()[0]["createdAt"]
    templates = client.get("/api/v1/templates", headers=auth_header)
    assert templates.status_code == 200
    assert len(templates.json()) >= 12
    template_id = templates.json()[0]["id"]
    assert client.post(f"/api/v1/templates/{template_id}/favorite", headers=auth_header).json()["favorite"] is True
    again = client.get("/api/v1/templates", headers=auth_header).json()
    assert next(item for item in again if item["id"] == template_id)["favorite"] is True


def test_rejects_non_image_and_isolates_quota(client, auth_header):
    rejected = client.post("/api/v1/images", files={"file": ("a.txt", b"hello", "text/plain")}, headers=auth_header)
    assert rejected.status_code == 400
    assert rejected.json()["code"] == "invalid_image"


def test_failed_compose_refunds_quota(client, auth_header, monkeypatch):
    upload = client.post("/api/v1/images", files={"file": ("a.png", _png(), "image/png")}, headers=auth_header)
    image_id = upload.json()["id"]

    class Boom:
        def analyze(self, _data):
            raise RuntimeError("模型暂时不可用")

    monkeypatch.setattr("app.services.vision.get_vision_provider", lambda: Boom())
    created = client.post("/api/v1/compose-tasks", json={"imageId": image_id}, headers=auth_header)
    assert created.status_code == 200, created.text
    assert created.json()["status"] == "failed"
    assert client.get("/api/v1/me", headers=auth_header).json()["quotaRemaining"] == 20
    retried = client.post(f"/api/v1/compose-tasks/{created.json()['id']}/retry", headers=auth_header)
    assert retried.json()["status"] == "failed"
    assert client.get("/api/v1/me", headers=auth_header).json()["quotaRemaining"] == 20


def test_compose_runs_through_celery_eager(client, auth_header):
    from app.core.config import get_settings

    settings = get_settings()
    previous = settings.compose_inline
    settings.compose_inline = False
    celery_app.conf.task_always_eager = True
    celery_app.conf.task_eager_propagates = True
    try:
        upload = client.post("/api/v1/images", files={"file": ("a.png", _png(), "image/png")}, headers=auth_header)
        assert upload.status_code == 200, upload.text
        created = client.post("/api/v1/compose-tasks", json={"imageId": upload.json()["id"]}, headers=auth_header)
        assert created.status_code == 200, created.text
        body = created.json()
        assert body["status"] == "succeeded"
        assert body["progress"] == 100
        assert len(body["schemes"]) == 3
    finally:
        settings.compose_inline = previous
        celery_app.conf.task_always_eager = False
        celery_app.conf.task_eager_propagates = False


def test_demo_login_and_worker_name(client):
    response = client.post("/api/v1/auth/login", json={"email": "demo@yipai.app", "password": "demo1234"})
    assert response.status_code == 200, response.text
    assert response.json()["guest"] is False
    assert "compose.run" in celery_app.tasks


def test_health(client):
    assert client.get("/api/v1/health").json()["status"] == "ok"
