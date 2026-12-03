from app.services.copywriting import get_copy_provider
from app.services.vision import Analysis

STYLES = ("minimal", "cute", "magazine")

_SLOTS = {
    "magazine": {
        "bottom": ((0, 0, 1, 0.76), (0.07, 0.79, 0.86, 0.11), (0.07, 0.90, 0.86, 0.06)),
        "top": ((0, 0.24, 1, 0.76), (0.07, 0.03, 0.86, 0.11), (0.07, 0.14, 0.86, 0.06)),
        "left": ((0.30, 0, 0.70, 1), (0.04, 0.08, 0.24, 0.16), (0.04, 0.28, 0.24, 0.14)),
        "right": ((0, 0, 0.70, 1), (0.73, 0.08, 0.24, 0.16), (0.73, 0.28, 0.24, 0.14)),
    },
    "cute": {
        "bottom": ((0.10, 0.08, 0.80, 0.60), (0.10, 0.72, 0.80, 0.10), (0.12, 0.84, 0.76, 0.08)),
        "top": ((0.10, 0.28, 0.80, 0.60), (0.10, 0.05, 0.80, 0.10), (0.12, 0.16, 0.76, 0.08)),
        "left": ((0.32, 0.14, 0.60, 0.68), (0.05, 0.18, 0.24, 0.14), (0.05, 0.36, 0.24, 0.14)),
        "right": ((0.08, 0.14, 0.60, 0.68), (0.71, 0.18, 0.24, 0.14), (0.71, 0.36, 0.24, 0.14)),
    },
    "minimal": {
        "bottom": ((0.08, 0.06, 0.84, 0.64), (0.08, 0.75, 0.84, 0.10), (0.08, 0.87, 0.84, 0.07)),
        "top": ((0.08, 0.28, 0.84, 0.64), (0.08, 0.05, 0.84, 0.10), (0.08, 0.16, 0.84, 0.07)),
        "left": ((0.34, 0.08, 0.58, 0.84), (0.05, 0.12, 0.26, 0.14), (0.05, 0.30, 0.26, 0.14)),
        "right": ((0.08, 0.08, 0.58, 0.84), (0.69, 0.12, 0.26, 0.14), (0.69, 0.30, 0.26, 0.14)),
    },
}


def _mix_white(color: str, amount: float) -> str:
    raw = color.lstrip("#")
    if len(raw) != 6:
        return "#F6F1EB"
    red, green, blue = int(raw[0:2], 16), int(raw[2:4], 16), int(raw[4:6], 16)
    red = int(red + (255 - red) * amount)
    green = int(green + (255 - green) * amount)
    blue = int(blue + (255 - blue) * amount)
    return f"#{red:02X}{green:02X}{blue:02X}"


def _readable(color: str) -> str:
    raw = color.lstrip("#")
    if len(raw) != 6:
        return "#2C2825"
    red, green, blue = int(raw[0:2], 16), int(raw[2:4], 16), int(raw[4:6], 16)
    luminance = (0.299 * red + 0.587 * green + 0.114 * blue) / 255
    return "#2C2825" if luminance > 0.62 else "#FFF8F3"


def _background(style: str, analysis: Analysis, template: dict | None) -> dict:
    if template and template.get("style") == style and template.get("background"):
        colors = list(template["background"])
    else:
        base = analysis.colors[0] if analysis.colors else "#E7D3C1"
        if style == "magazine":
            colors = ["#241C1A", base]
        elif style == "cute":
            colors = [_mix_white(base, 0.7), _mix_white(base, 0.42)]
        else:
            colors = [_mix_white(base, 0.9), _mix_white(base, 0.74)]
    if len(colors) == 1:
        colors = [colors[0], colors[0]]
    if style == "minimal":
        return {"type": "solid", "colors": [colors[0]], "angle": 0}
    return {"type": "gradient", "colors": colors[:2], "angle": 152}


def _layer(layer_id: str, layer_type: str, rect: tuple[float, float, float, float], z: int, props: dict, rotation: float = 0) -> dict:
    x, y, w, h = rect
    return {
        "id": layer_id,
        "type": layer_type,
        "x": round(x, 4),
        "y": round(y, 4),
        "w": round(w, 4),
        "h": round(h, 4),
        "rotation": rotation,
        "z": z,
        "locked": False,
        "props": props,
    }


def _sticker_anchor(subject: dict) -> tuple[float, float]:
    center_x = subject["x"] + subject["w"] / 2
    center_y = subject["y"] + subject["h"] / 2
    x = 0.06 if center_x > 0.5 else 0.76
    y = 0.05 if center_y > 0.5 else 0.78
    return x, y


def build_layout(analysis: Analysis, style: str, image_id: str, template: dict | None = None) -> dict:
    whitespace = analysis.whitespace if analysis.whitespace in _SLOTS[style] else "bottom"
    photo, title_box, subtitle_box = _SLOTS[style][whitespace]
    title, subtitle = get_copy_provider().lines(analysis.category, style)
    background = _background(style, analysis, template)
    ink = _readable(background["colors"][0] if style == "magazine" else background["colors"][-1])
    font_family = {"minimal": "sans", "cute": "rounded", "magazine": "serif"}[style]
    align = "center" if style == "cute" and whitespace in {"top", "bottom"} else "left"
    title_scale = {"minimal": 0.052, "cute": 0.056, "magazine": 0.062}[style]
    radius = {"minimal": 0.045, "cute": 0.14, "magazine": 0}[style]
    canvas = {"width": 1080, "height": 1440 if style == "magazine" and whitespace in {"top", "bottom"} else 1350}
    layers = [
        _layer(
            f"{style}-photo",
            "image",
            photo,
            1,
            {"source": "primary", "imageId": image_id, "radius": radius},
        )
    ]
    if style == "minimal":
        layers.append(
            _layer(
                f"{style}-frame",
                "decoration",
                photo,
                2,
                {"kind": "frame", "color": "#FFFFFF", "stroke": 2.5},
            )
        )
    if style == "magazine":
        if whitespace == "bottom":
            bar = (0, 0.76, 1, 0.24)
        elif whitespace == "top":
            bar = (0, 0, 1, 0.24)
        elif whitespace == "left":
            bar = (0, 0, 0.30, 1)
        else:
            bar = (0.70, 0, 0.30, 1)
        layers.append(_layer(f"{style}-bar", "decoration", bar, 3, {"kind": "bar", "color": background["colors"][0]}))
    layers.append(
        _layer(
            f"{style}-title",
            "text",
            title_box,
            5,
            {
                "text": title,
                "fontScale": title_scale,
                "color": ink,
                "fontWeight": "bold",
                "align": align,
                "fontFamily": font_family,
            },
        )
    )
    layers.append(
        _layer(
            f"{style}-subtitle",
            "text",
            subtitle_box,
            4,
            {
                "text": subtitle,
                "fontScale": 0.03,
                "color": ink,
                "fontWeight": "regular",
                "align": align,
                "fontFamily": font_family,
            },
        )
    )
    if style == "cute":
        kinds = list(template.get("stickers") or ["sparkle", "heart"]) if template and template.get("style") == style else ["sparkle", "heart"]
        anchor_x, anchor_y = _sticker_anchor(analysis.subject)
        accent = background["colors"][-1]
        for index, kind in enumerate(kinds[:2]):
            layers.append(
                _layer(
                    f"{style}-sticker-{index + 1}",
                    "sticker",
                    (
                        round(min(0.82, max(0.02, anchor_x + index * 0.1)), 4),
                        round(min(0.82, max(0.02, anchor_y - index * 0.1)), 4),
                        0.14,
                        0.12,
                    ),
                    6 + index,
                    {"kind": kind, "color": accent},
                    rotation=-0.12 if index == 0 else 0.08,
                )
            )
    return {
        "version": 1,
        "style": style,
        "canvas": canvas,
        "background": background,
        "layers": layers,
    }


def build_schemes(analysis: Analysis, image_id: str, template: dict | None = None) -> list[dict]:
    return [build_layout(analysis, style, image_id, template) for style in STYLES]
