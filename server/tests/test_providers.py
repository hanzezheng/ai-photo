import base64

import httpx

from app.services.image_gen import HttpImageGenProvider, get_image_gen_provider
from app.services.vision import Analysis, HttpVisionProvider


def test_http_vision_uses_bearer_and_payload():
    sample = Analysis(
        width=10,
        height=20,
        brightness=0.4,
        colors=["#ABCDEF"],
        subject={"x": 0.1, "y": 0.2, "w": 0.3, "h": 0.4},
        whitespace="left",
        whitespace_scores={"left": 0.01},
        category="daily",
        category_confidence=0.5,
        category_source="provider",
        style_hint="minimal",
        provider="remote",
    )

    def handler(request: httpx.Request) -> httpx.Response:
        assert request.headers["authorization"] == "Bearer secret"
        assert request.url.path == "/see"
        return httpx.Response(200, json=sample.to_dict())

    provider = HttpVisionProvider(
        "http://models.test/see",
        "secret",
        "vision-x",
        client=httpx.Client(transport=httpx.MockTransport(handler)),
    )
    result = provider.analyze(b"bytes")
    assert result.category == "daily"
    assert result.whitespace == "left"


def test_http_image_gen_decodes_payload():
    encoded = base64.b64encode(b"png-bytes").decode()

    def handler(request: httpx.Request) -> httpx.Response:
        return httpx.Response(200, json={"data": encoded})

    provider = HttpImageGenProvider(
        "http://models.test/images",
        None,
        "image-x",
        client=httpx.Client(transport=httpx.MockTransport(handler)),
    )
    assert provider.generate("sticker", (128, 128)) == b"png-bytes"


def test_image_gen_disabled_without_url():
    assert get_image_gen_provider() is None
