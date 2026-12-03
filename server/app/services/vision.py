from dataclasses import dataclass

import httpx
import numpy as np
from PIL import Image

from app.core.config import get_settings


@dataclass
class Analysis:
    width: int
    height: int
    brightness: float
    colors: list[str]
    subject: dict
    whitespace: str
    whitespace_scores: dict
    category: str
    category_confidence: float
    category_source: str
    style_hint: str
    provider: str

    def to_dict(self) -> dict:
        return {
            "width": self.width,
            "height": self.height,
            "brightness": round(float(self.brightness), 4),
            "colors": self.colors,
            "subject": {key: round(float(value), 4) for key, value in self.subject.items()},
            "whitespace": self.whitespace,
            "whitespaceScores": {key: round(float(value), 4) for key, value in self.whitespace_scores.items()},
            "category": self.category,
            "categoryConfidence": round(float(self.category_confidence), 4),
            "categorySource": self.category_source,
            "styleHint": self.style_hint,
            "provider": self.provider,
        }

    @classmethod
    def from_dict(cls, data: dict) -> "Analysis":
        scores = data.get("whitespaceScores") or data.get("whitespace_scores") or {}
        return cls(
            width=int(data["width"]),
            height=int(data["height"]),
            brightness=float(data["brightness"]),
            colors=list(data.get("colors") or []),
            subject=dict(data["subject"]),
            whitespace=str(data["whitespace"]),
            whitespace_scores={key: float(value) for key, value in scores.items()},
            category=str(data["category"]),
            category_confidence=float(data.get("categoryConfidence") or data.get("category_confidence") or 0),
            category_source=str(data.get("categorySource") or data.get("category_source") or "provider"),
            style_hint=str(data.get("styleHint") or data.get("style_hint") or "minimal"),
            provider=str(data.get("provider") or "http"),
        )


def _hex_color(rgb: tuple[int, int, int]) -> str:
    return "#{:02X}{:02X}{:02X}".format(*rgb)


def _dominant_colors(image: Image.Image, count: int = 5) -> list[str]:
    small = image.convert("RGB").resize((80, 80))
    quantized = small.quantize(colors=count, method=Image.Quantize.MEDIANCUT)
    palette = quantized.getpalette() or []
    pairs: list[tuple[int, tuple[int, int, int]]] = []
    for uses, index in quantized.getcolors() or []:
        channel = index * 3
        rgb = tuple(palette[channel : channel + 3])
        if len(rgb) == 3:
            pairs.append((uses, rgb))  # type: ignore[arg-type]
    pairs.sort(key=lambda item: item[0], reverse=True)
    colors = []
    for _, rgb in pairs:
        color = _hex_color(rgb)
        if color not in colors:
            colors.append(color)
    return colors[:count] or ["#E7D3C1"]


def _edge_mask(gray: np.ndarray) -> np.ndarray:
    try:
        import cv2

        return cv2.Canny(gray, 80, 160) > 0
    except Exception:
        values = gray.astype(np.float32)
        gradient_x = np.zeros_like(values)
        gradient_y = np.zeros_like(values)
        gradient_x[:, 1:] = np.abs(values[:, 1:] - values[:, :-1])
        gradient_y[1:, :] = np.abs(values[1:, :] - values[:-1, :])
        return (gradient_x + gradient_y) > 40


def _subject_box(mask: np.ndarray) -> dict:
    height, width = mask.shape
    grid = 6
    best_score = -1.0
    best = (0.2, 0.2, 0.6, 0.6)
    cell_h = height / grid
    cell_w = width / grid
    for row in range(grid):
        for col in range(grid):
            for row_end in range(row + 1, grid + 1):
                for col_end in range(col + 1, grid + 1):
                    area = (row_end - row) * (col_end - col)
                    if area > 16:
                        continue
                    y0, y1 = int(row * cell_h), max(int(row_end * cell_h), int(row * cell_h) + 1)
                    x0, x1 = int(col * cell_w), max(int(col_end * cell_w), int(col * cell_w) + 1)
                    density = float(mask[y0:y1, x0:x1].mean())
                    score = density if 2 <= area <= 12 else density * 0.55
                    if score > best_score:
                        best_score = score
                        best = (x0 / width, y0 / height, (x1 - x0) / width, (y1 - y0) / height)
    if best_score < 0.02:
        return {"x": 0.25, "y": 0.22, "w": 0.5, "h": 0.5}
    return {"x": best[0], "y": best[1], "w": best[2], "h": best[3]}


def _whitespace(mask: np.ndarray) -> tuple[str, dict]:
    height, width = mask.shape
    scores = {
        "top": float(mask[: height // 4, :].mean()) if height else 0,
        "bottom": float(mask[3 * height // 4 :, :].mean()) if height else 0,
        "left": float(mask[:, : width // 4].mean()) if width else 0,
        "right": float(mask[:, 3 * width // 4 :].mean()) if width else 0,
    }
    side = min(scores, key=scores.get)
    return side, scores


def _scene(image: Image.Image, subject: dict) -> tuple[str, float, str, str]:
    sample = np.asarray(image.convert("RGB").resize((64, 64)), dtype=np.int16)
    red, green, blue = sample[:, :, 0], sample[:, :, 1], sample[:, :, 2]
    skin = (
        (red > 95)
        & (green > 70)
        & (blue > 40)
        & (red > green)
        & (green > blue)
        & ((red - green) > 12)
        & ((red - green) < 70)
    )
    skin_ratio = float(skin.mean())
    warm_ratio = float(((red > blue + 25) & (red > green) & (red > 90)).mean())
    green_ratio = float(((green > red + 10) & (green > blue) & (green > 60)).mean())
    blue_ratio = float(((blue > red + 15) & (blue > 70)).mean())
    center_x = subject["x"] + subject["w"] / 2
    center_y = subject["y"] + subject["h"] / 2
    central = 0.3 < center_x < 0.7 and 0.22 < center_y < 0.75
    if skin_ratio > 0.15 and central:
        return "portrait", min(0.9, 0.45 + skin_ratio), "heuristic", "magazine"
    if warm_ratio > 0.35 and green_ratio < 0.3:
        return "food", min(0.8, 0.4 + warm_ratio / 2), "heuristic", "cute"
    if green_ratio > 0.22 or blue_ratio > 0.28:
        return "travel", min(0.75, 0.4 + max(green_ratio, blue_ratio)), "heuristic", "minimal"
    return "daily", 0.35, "heuristic", "minimal"


class LocalVisionProvider:
    name = "local"

    def analyze(self, image_bytes: bytes) -> Analysis:
        from io import BytesIO

        image = Image.open(BytesIO(image_bytes)).convert("RGB")
        small = image.resize((160, 160))
        array = np.asarray(small, dtype=np.uint8)
        try:
            import cv2

            gray = cv2.cvtColor(array, cv2.COLOR_RGB2GRAY)
            provider = "local-opencv"
        except Exception:
            gray = array.mean(axis=2).astype(np.uint8)
            provider = "local-numpy"
        mask = _edge_mask(gray)
        subject = _subject_box(mask)
        side, scores = _whitespace(mask)
        category, confidence, source, hint = _scene(image, subject)
        brightness = float(np.asarray(small).mean() / 255)
        return Analysis(
            width=image.width,
            height=image.height,
            brightness=brightness,
            colors=_dominant_colors(image),
            subject=subject,
            whitespace=side,
            whitespace_scores=scores,
            category=category,
            category_confidence=confidence,
            category_source=source,
            style_hint=hint,
            provider=provider,
        )


class HttpVisionProvider:
    name = "http"

    def __init__(self, url: str, api_key: str | None, model: str, client: httpx.Client | None = None):
        self.url = url
        self.api_key = api_key
        self.model = model
        self._client = client

    def analyze(self, image_bytes: bytes) -> Analysis:
        headers = {"Authorization": f"Bearer {self.api_key}"} if self.api_key else {}
        client = self._client or httpx.Client(timeout=60)
        owns_client = self._client is None
        try:
            response = client.post(
                self.url,
                headers=headers,
                data={"model": self.model},
                files={"file": ("photo.jpg", image_bytes, "image/jpeg")},
            )
            response.raise_for_status()
            return Analysis.from_dict(response.json())
        finally:
            if owns_client:
                client.close()


def get_vision_provider():
    settings = get_settings()
    if settings.vision_url:
        return HttpVisionProvider(settings.vision_url, settings.vision_api_key, settings.vision_model)
    return LocalVisionProvider()
