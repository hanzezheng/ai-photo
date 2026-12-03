from io import BytesIO

from PIL import Image, ImageDraw

from app.services.vision import LocalVisionProvider


def _png(image: Image.Image) -> bytes:
    buffer = BytesIO()
    image.save(buffer, format="PNG")
    return buffer.getvalue()


def test_finds_subject_and_bottom_whitespace():
    image = Image.new("RGB", (320, 400), (246, 241, 235))
    draw = ImageDraw.Draw(image)
    draw.ellipse((110, 40, 210, 150), fill=(40, 40, 40))
    result = LocalVisionProvider().analyze(_png(image))
    assert result.provider.startswith("local")
    assert result.whitespace == "bottom"
    assert result.subject["y"] < 0.55
    assert result.colors
    assert result.category_source == "heuristic"


def test_warm_frame_leans_food():
    image = Image.new("RGB", (200, 200), (214, 96, 48))
    draw = ImageDraw.Draw(image)
    draw.rectangle((30, 30, 170, 150), outline=(80, 30, 10), width=6)
    result = LocalVisionProvider().analyze(_png(image))
    assert result.category == "food"
    assert result.category_confidence >= 0.4
