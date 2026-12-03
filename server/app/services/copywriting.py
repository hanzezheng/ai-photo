import httpx

from app.core.config import get_settings

COPY = {
    "travel": {
        "minimal": ("在路上", "把沿途的光留下来"),
        "cute": ("出发呀", "今天的风也很温柔"),
        "magazine": ("WANDER", "一趟临时起意的行程"),
    },
    "food": {
        "minimal": ("好好吃饭", "认真对待这一餐"),
        "cute": ("今天吃这个", "味道先记在这里"),
        "magazine": ("ON THE TABLE", "一盘刚刚好的热气"),
    },
    "pet": {
        "minimal": ("在一起", "它看向你的这一眼"),
        "cute": ("今日份可爱", "毛茸茸的日常"),
        "magazine": ("COMPANION", "家里最重要的成员"),
    },
    "daily": {
        "minimal": ("平常的一天", "也值得被做成一张图"),
        "cute": ("小日子", "把喜欢的瞬间留下"),
        "magazine": ("DAILY", "生活不需要很隆重"),
    },
    "portrait": {
        "minimal": ("此刻", "光线刚好"),
        "cute": ("看镜头", "这张很喜欢"),
        "magazine": ("PORTRAIT", "留给这一张的标题"),
    },
    "festival": {
        "minimal": ("节日快乐", "把祝福说得轻一点"),
        "cute": ("送你一朵小花", "今天要开心"),
        "magazine": ("FOR YOU", "一份刚刚做好的祝福"),
    },
}


class LocalCopyProvider:
    name = "local-copy"

    def lines(self, category: str, style: str) -> tuple[str, str]:
        group = COPY.get(category, COPY["daily"])
        return group.get(style, group["minimal"])


class HttpCopyProvider:
    name = "http-copy"

    def __init__(self, url: str, api_key: str | None, model: str, client: httpx.Client | None = None):
        self.url = url
        self.api_key = api_key
        self.model = model
        self._client = client

    def lines(self, category: str, style: str) -> tuple[str, str]:
        headers = {"Authorization": f"Bearer {self.api_key}"} if self.api_key else {}
        client = self._client or httpx.Client(timeout=30)
        owns_client = self._client is None
        try:
            response = client.post(
                self.url,
                headers=headers,
                json={"model": self.model, "category": category, "style": style},
            )
            response.raise_for_status()
            payload = response.json()
            return str(payload["title"]), str(payload["subtitle"])
        finally:
            if owns_client:
                client.close()


def get_copy_provider():
    settings = get_settings()
    if settings.copy_url:
        return HttpCopyProvider(settings.copy_url, settings.copy_api_key, settings.copy_model)
    return LocalCopyProvider()
