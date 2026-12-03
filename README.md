# 一拍成图

拍一张照片，做成一张好看的图片。

这是可以交互的移动端原型：拍照或相册选图，识别色彩、主体和留白，生成简约、可爱、杂志三种版式，再在图层编辑器里改文字、贴纸、背景和层级，最后导出。

开发和验证都在云端完成，不需要在个人电脑安装 Flutter、数据库或 Docker。

## 目录

- `app/` Flutter 客户端，Android、iOS 和 Web。
- `server/` FastAPI 服务、视觉分析、规则排版、数据库迁移。
- `docs/design-system.md` 视觉规范。
- `docs/api.md` 接口和编辑文档。
- `docker-compose.yml` PostgreSQL、Redis、API 和 Celery worker。

## 云端运行

数据库：

```bash
sudo docker compose up -d db redis
```

后端：

```bash
cd server
python3 -m venv .venv
. .venv/bin/activate
pip install -r requirements.txt
export DATABASE_URL=postgresql+psycopg://yipai:yipai@localhost:5432/yipai
export COMPOSE_INLINE=true
export DATA_DIR=./data
alembic upgrade head
uvicorn app.main:app --host 127.0.0.1 --port 8000
```

`COMPOSE_INLINE=false` 时，配图交给 worker：

```bash
celery -A app.worker.celery_app worker --loglevel=INFO
```

也可以直接 `docker compose up --build`，API 和 worker 会一起启动。

客户端：

```bash
export PATH="/opt/flutter/bin:$PATH"
cd app
flutter pub get
flutter run -d web-server --web-port 8090 --dart-define=API_BASE=http://127.0.0.1:8000
```

浏览器打开 `http://127.0.0.1:8090`。没有摄像头时，选图页可以用「试用示例照片」。旋转后的预览会按转正后的比例放进圆角框，导出时优先唤起系统分享，不能分享时再下载。演示账号是 `demo@yipai.app` / `demo1234`。

Android 和 iOS 工程已经生成。相机和相册权限写在对应的清单里。真机运行：

```bash
flutter run -d <device> --dart-define=API_BASE=http://<云端地址>:8000
```

## 测试

```bash
cd server && .venv/bin/pytest
cd app && flutter test
```

## 替换 AI 服务

默认不调用外部模型。设置这些环境变量后，同一套任务接口会改走对应服务：

- `VISION_URL` / `VISION_API_KEY`：上传图片，返回分析 JSON。
- `COPY_URL` / `COPY_API_KEY`：按分类和风格返回 `title`、`subtitle`。
- `IMAGE_GEN_URL` / `IMAGE_GEN_API_KEY`：按提示返回 base64 图片。当前配图不依赖它。
- `S3_ENDPOINT`、`S3_BUCKET`、`S3_ACCESS_KEY`、`S3_SECRET_KEY`：原图改存到 S3 兼容存储。

排版仍由规则引擎完成，保证文字落在留白处，预览和导出用同一份文档。
