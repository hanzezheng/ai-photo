from pydantic import BaseModel, ConfigDict, Field


def _camel(name: str) -> str:
    head, *tail = name.split("_")
    return head + "".join(part.capitalize() for part in tail)


class APIModel(BaseModel):
    model_config = ConfigDict(alias_generator=_camel, populate_by_name=True)


class AuthOut(APIModel):
    access_token: str
    user_id: str
    display_name: str
    guest: bool
    quota_remaining: int
    quota_total: int


class LoginIn(APIModel):
    email: str
    password: str


class MeOut(APIModel):
    user_id: str
    display_name: str
    email: str | None
    guest: bool
    quota_remaining: int
    quota_total: int


class ImageOut(APIModel):
    id: str
    width: int
    height: int
    content_type: str


class ComposeIn(APIModel):
    image_id: str
    category: str | None = None
    template_id: str | None = None


class ComposeOut(APIModel):
    id: str
    status: str
    progress: int
    error: str | None = None
    attempts: int
    image_id: str
    analysis: dict | None = None
    schemes: list[dict] | None = None
    created_at: str


class ProjectIn(APIModel):
    title: str = "未命名作品"
    document: dict
    style: str | None = None
    source_image_id: str | None = None
    task_id: str | None = None


class ProjectOut(APIModel):
    id: str
    title: str
    style: str | None
    document: dict
    source_image_id: str | None
    task_id: str | None
    updated_at: str


class ExportIn(APIModel):
    width: int = Field(default=1080, ge=100, le=4096)
    height: int = Field(default=1350, ge=100, le=4096)


class ExportOut(APIModel):
    id: str
    project_id: str
    width: int
    height: int


class TemplateOut(APIModel):
    id: str
    category: str
    name: str
    blurb: str
    style: str
    background: list[str]
    stickers: list[str]
    favorite: bool
