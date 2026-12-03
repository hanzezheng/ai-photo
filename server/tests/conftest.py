import os
from pathlib import Path

ROOT = Path("/tmp/yipai-pytest")
ROOT.mkdir(parents=True, exist_ok=True)
os.environ["DATABASE_URL"] = f"sqlite:///{ROOT / 'test.db'}"
os.environ["DATA_DIR"] = str(ROOT / "data")
os.environ["COMPOSE_INLINE"] = "true"
os.environ["COMPOSE_ATTEMPTS"] = "1"
os.environ["JWT_SECRET"] = "test-secret"
os.environ["VISION_URL"] = ""
os.environ["COPY_URL"] = ""
os.environ["IMAGE_GEN_URL"] = ""

import pytest
from fastapi.testclient import TestClient

from app.core.db import engine
from app.main import app
from app.models import Base


@pytest.fixture()
def client():
    Base.metadata.drop_all(bind=engine)
    Base.metadata.create_all(bind=engine)
    with TestClient(app) as test_client:
        yield test_client


@pytest.fixture()
def auth_header(client: TestClient):
    response = client.post("/api/v1/auth/guest")
    assert response.status_code == 200, response.text
    token = response.json()["accessToken"]
    return {"Authorization": f"Bearer {token}"}
