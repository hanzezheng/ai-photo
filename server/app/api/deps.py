from fastapi import Depends, Header
from sqlalchemy.orm import Session

from app.core.db import SessionLocal
from app.core.errors import AppError
from app.core.security import decode_token
from app.models import User


def get_db():
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()


def get_current_user(
    authorization: str | None = Header(default=None),
    db: Session = Depends(get_db),
) -> User:
    if not authorization or not authorization.lower().startswith("bearer "):
        raise AppError("unauthorized", "请先登录", 401)
    token = authorization.split(" ", 1)[1].strip()
    try:
        user_id = decode_token(token)
    except Exception as exc:
        raise AppError("unauthorized", "登录已失效", 401) from exc
    user = db.get(User, user_id)
    if user is None:
        raise AppError("unauthorized", "用户不存在", 401)
    return user
