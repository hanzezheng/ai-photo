from app.services.layout import STYLES, build_layout, build_schemes
from app.services.vision import Analysis


def _analysis(whitespace: str) -> Analysis:
    return Analysis(
        width=800,
        height=1000,
        brightness=0.7,
        colors=["#E07A5F", "#F6F1EB"],
        subject={"x": 0.3, "y": 0.2, "w": 0.4, "h": 0.35},
        whitespace=whitespace,
        whitespace_scores={"top": 0.2, "bottom": 0.01, "left": 0.1, "right": 0.1},
        category="travel",
        category_confidence=0.7,
        category_source="heuristic",
        style_hint="minimal",
        provider="test",
    )


def _title(document: dict) -> dict:
    return next(layer for layer in document["layers"] if layer["id"].endswith("-title"))


def test_three_styles_keep_photo_and_text():
    schemes = build_schemes(_analysis("bottom"), "img-1")
    assert [item["style"] for item in schemes] == list(STYLES)
    for document in schemes:
        types = {layer["type"] for layer in document["layers"]}
        assert {"image", "text"} <= types
        assert document["canvas"]["width"] == 1080
        for layer in document["layers"]:
            assert 0 <= layer["x"] <= 1
            assert 0 <= layer["y"] <= 1
            assert layer["w"] > 0 and layer["x"] + layer["w"] <= 1.001
            assert layer["h"] > 0 and layer["y"] + layer["h"] <= 1.001


def test_text_sits_in_whitespace():
    for whitespace, check in {
        "bottom": lambda layer: layer["y"] >= 0.7,
        "top": lambda layer: layer["y"] <= 0.1,
        "left": lambda layer: layer["x"] <= 0.1,
        "right": lambda layer: layer["x"] >= 0.68,
    }.items():
        for style in STYLES:
            document = build_layout(_analysis(whitespace), style, "img")
            assert check(_title(document)), (style, whitespace, _title(document))


def test_magazine_title_stays_readable_on_dark_bar():
    for side in ("top", "bottom", "left", "right"):
        document = build_layout(_analysis(side), "magazine", "img")
        assert _title(document)["props"]["color"] == "#FFF8F3"


def test_template_colors_apply_to_matching_style():
    document = build_layout(
        _analysis("bottom"),
        "cute",
        "img",
        {"style": "cute", "background": ["#111111", "#222222"], "stickers": ["star"]},
    )
    assert document["background"]["colors"][0] == "#111111"
    kinds = [layer["props"]["kind"] for layer in document["layers"] if layer["type"] == "sticker"]
    assert kinds == ["star"]
