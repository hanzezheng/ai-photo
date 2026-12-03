from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.security import hash_password
from app.models import Quota, Template, User

TEMPLATES = [
    ("tpl_travel_note", "travel", "旅途手记", "大留白和一行标题", "minimal", ["#F4EDE4", "#E7D3C1"], [], 10),
    ("tpl_travel_cover", "travel", "城市封面", "杂志式大标题", "magazine", ["#1F1B19", "#E07A5F"], ["line"], 11),
    ("tpl_food_menu", "food", "今日菜单", "暖色和贴纸", "cute", ["#FFE8D2", "#F6C7A1"], ["heart", "sparkle"], 20),
    ("tpl_food_clean", "food", "好好吃饭", "干净的餐桌卡片", "minimal", ["#FFF8F1", "#F0D9C4"], [], 21),
    ("tpl_pet_cute", "pet", "毛孩子", "圆角和小心心", "cute", ["#FDE8EF", "#F8C9D4"], ["heart", "blossom"], 30),
    ("tpl_pet_home", "pet", "在家的一天", "轻柔的日常", "minimal", ["#F7F1EA", "#E5D5C6"], ["sun"], 31),
    ("tpl_daily_note", "daily", "生活碎片", "适合随手一拍", "minimal", ["#F6F1EB", "#E7DCD2"], [], 40),
    ("tpl_daily_joy", "daily", "小确幸", "软软的装饰", "cute", ["#FFF1E4", "#F3C7A8"], ["sparkle", "star"], 41),
    ("tpl_portrait_cover", "portrait", "封面肖像", "人物居中，标题压边", "magazine", ["#241F1E", "#C4624A"], ["line"], 50),
    ("tpl_portrait_soft", "portrait", "柔光写真", "浅色边框", "minimal", ["#F8F2EE", "#E8D2C8"], [], 51),
    ("tpl_fest_hello", "festival", "节日问候", "祝福语和贴纸", "cute", ["#FDECEC", "#F3C1C1"], ["star", "blossom"], 60),
    ("tpl_fest_poster", "festival", "节日海报", "醒目的一句祝福", "magazine", ["#3A1D24", "#E07A5F"], ["star"], 61),
]

DEMO_EMAIL = "demo@yipai.app"
DEMO_PASSWORD = "demo1234"


def seed(db: Session) -> None:
    if db.scalar(select(Template).limit(1)) is None:
        for item in TEMPLATES:
            db.add(
                Template(
                    id=item[0],
                    category=item[1],
                    name=item[2],
                    blurb=item[3],
                    style=item[4],
                    background_json=item[5],
                    stickers_json=item[6],
                    sort_order=item[7],
                )
            )
    demo = db.scalar(select(User).where(User.email == DEMO_EMAIL))
    if demo is None:
        demo = User(email=DEMO_EMAIL, display_name="小满", password_hash=hash_password(DEMO_PASSWORD), is_guest=False)
        db.add(demo)
        db.flush()
        db.add(Quota(user_id=demo.id, remaining=20, total=20))
    db.commit()
