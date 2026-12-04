# 一拍成图 API

基础路径：`/api/v1`。除健康检查外，请求头带 `Authorization: Bearer <token>`。

错误格式：

```json
{"code": "quota_exceeded", "message": "创作额度已用完"}
```

## 鉴权

- `POST /auth/guest` 创建访客和 20 次额度。
- `POST /auth/login` 演示账号 `demo@yipai.app` / `demo1234`。
- `GET /me` 返回昵称、是否访客、剩余额度。

## 图片与配图

- `POST /images` 上传 JPG、PNG 或 WebP，最大 12MB。
- `GET /images/{id}/content` 读取原图，只能看自己的。
- `POST /compose-tasks` 创建任务。可选 `category`（travel、food、pet、daily、portrait、festival）和 `templateId`。
- `GET /compose-tasks/{id}` 查询进度。成功时 `schemes` 是三份编辑文档，`analysis` 带主体、留白、颜色、场景和置信度。
- `POST /compose-tasks/{id}/retry` 失败或想重做时重试。失败会退回额度。
- `GET /compose-tasks` 当前用户的任务历史，含 `createdAt`。

默认视觉实现是本机的 Pillow / OpenCV：主色、明暗、主体大致区域、留白方向，以及带置信度的场景猜测。配置 `VISION_URL` 后改为调用外部视觉模型，业务代码不写死厂商。文案和图生图同样通过 `COPY_URL`、`IMAGE_GEN_URL` 替换。未配置时使用本地文案，不调用图生图。

## 模板、作品、导出

- `GET /templates` 模板列表，含是否收藏。
- `POST /templates/{id}/favorite` 与 `DELETE` 收藏或取消。
- `PUT /projects/{id}` 保存编辑文档。
- `GET /projects` 当前用户的作品列表，含标题、风格、编辑文档、`sourceImageId` 和 `updatedAt`。
- `POST /projects/{id}/exports` 记录一次高清导出。像素由客户端按同一份文档渲染，保证预览和成片一致。

## 编辑文档

```json
{
  "version": 1,
  "style": "minimal",
  "canvas": {"width": 1080, "height": 1350},
  "background": {"type": "gradient", "colors": ["#F6F1EB", "#E7D3C1"], "angle": 152},
  "layers": [
    {"id": "minimal-photo", "type": "image", "x": 0.08, "y": 0.06, "w": 0.84, "h": 0.64, "rotation": 0, "z": 1, "locked": false, "props": {"source": "primary", "radius": 0.045}}
  ]
}
```

`x`、`y`、`w`、`h` 和文字的 `fontScale` 都相对画布。文字放在留白一侧，不靠模型随机猜位置。

## 任务状态

`pending`、`running`、`succeeded`、`failed`。`COMPOSE_INLINE=true` 时在请求里跑完；否则由 Celery 消费 `compose.run`，客户端轮询进度。每次失败会再试一次，仍然失败则标记原因并退回额度。调用写在 `ai_calls`，本地分析的费用记为 0。
