import base64

import httpx

from app.core.config import get_settings


class HttpImageGenProvider:
    """可选的图像生成接口。未配置地址时不会被调用。"""

    name = "http-image"

    def __init__(self, url: str, api_key: str | None, model: str, client: httpx.Client | None = None):
        self.url = url
        self.api_key = api_key
        self.model = model
        self._client = client

    def generate(self, prompt: str, size: tuple[int, int]) -> bytes:
        headers = {"Authorization": f"Bearer {self.api_key}"} if self.api_key else {}
        client = self._client or httpx.Client(timeout=90)
        owns_client = self._client is None
        try:
            response = client.post(
                self.url,
                headers=headers,
                json={"model": self.model, "prompt": prompt, "width": size[0], "height": size[1]},
            )
            response.raise_for_status()
            payload = response.json()
            return base64.b64decode(payload["data"])
        finally:
            if owns_client:
                client.close()


def get_image_gen_provider() -> HttpImageGenProvider | None:
    settings = get_settings()
    if not settings.image_gen_url:
        return None
    return HttpImageGenProvider(settings.image_gen_url, settings.image_gen_api_key, settings.image_gen_model)
