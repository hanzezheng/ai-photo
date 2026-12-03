from functools import lru_cache

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    database_url: str = "sqlite:///./data/yipai.db"
    redis_url: str = "redis://localhost:6379/0"
    jwt_secret: str = "dev-only-change-me"
    jwt_ttl_days: int = 14
    compose_inline: bool = True
    compose_attempts: int = 2
    data_dir: str = "./data"
    vision_url: str | None = None
    vision_api_key: str | None = None
    vision_model: str = "vision"
    copy_url: str | None = None
    copy_api_key: str | None = None
    copy_model: str = "copy"
    image_gen_url: str | None = None
    image_gen_api_key: str | None = None
    image_gen_model: str = "image"
    s3_endpoint: str | None = None
    s3_bucket: str | None = None
    s3_access_key: str | None = None
    s3_secret_key: str | None = None
    s3_region: str = "us-east-1"
    max_upload_bytes: int = 12 * 1024 * 1024


@lru_cache
def get_settings() -> Settings:
    return Settings()
