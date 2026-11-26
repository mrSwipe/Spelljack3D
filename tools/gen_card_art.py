#!/usr/bin/env python3
# gen_card_art.py — драфтовый арт Spelljack 3D: рамки карт, рубашка, сукно стола.
# Требуется Pillow (pip install pillow). Запуск из корня проекта:
#   python3 tools/gen_card_art.py
#
# Карта рисуется в «пикселях карты» 112x156 (как в Defold-версии) и
# сохраняется в 2x (224x312) — текстура для 3D-карты (QuadMesh 0.9 x 1.254).
# Рамка = стихия × вид: frame_<стихия>_<вид>.png в assets/cards/.
# Раскладка (координаты от центра карты, y вверх) совпадает с позициями
# Label3D в scripts/scene/card.gd — меняйте вместе:
#   шапка   y  78..48  цвет стихии, слева золотая монета MT (-36, 52), справа вид карты
#   арт     y  46..-4  значок стихии (у заклинаний — ещё звезда в углу)
#   имя     y  -6..-28 светлая плашка (имя — Label3D)
#   низ     y -32..-74 атака: красный бейдж ATK; щит: синий бейдж прочности;
#                      заклинание: поле текста эффекта
# Шрифт — Noto Sans (OFL, assets/fonts/OFL.txt).

import math, os
from PIL import Image, ImageDraw, ImageFilter, ImageFont

W, H = 112, 156
S = 4  # суперсэмплинг для сглаживания
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
IMG = os.path.join(ROOT, "assets", "cards")
FONT = os.path.join(ROOT, "assets", "fonts", "NotoSans-Bold.ttf")
OUT_SCALE = 2  # итоговый размер текстуры = 112x156 * OUT_SCALE

PARCHMENT = (246, 241, 230)
INK = (29, 34, 48)
GOLD = (242, 196, 74)
GOLD_DARK = (150, 108, 20)
ATK_RED = (196, 52, 52)
DEF_BLUE = (44, 104, 176)

# стихия: (цвет шапки, фон окна арта, значок)
ELEMENTS = {
    "fire":  ((196, 70, 40),  (250, 224, 208), "flame"),
    "water": ((40, 110, 190), (212, 229, 246), "drop"),
    "earth": ((128, 94, 52),  (236, 225, 206), "mountain"),
    "air":   ((52, 156, 146), (212, 240, 236), "wind"),
    "light": ((200, 152, 30), (250, 241, 206), "sun"),
    "dark":  ((88, 58, 128),  (228, 218, 240), "moon"),
}
KIND_LABEL = {"attack": "АТАКА", "defense": "ЩИТ", "spell": "ЗАКЛИНАНИЕ"}


def P(x, y):
    """Координаты от центра карты (y вверх) -> пиксели суперсэмпла."""
    return ((W / 2 + x) * S, (H / 2 - y) * S)


def box(x0, y0, x1, y1):
    (a, b), (c, d) = P(x0, y1), P(x1, y0)
    return [a, b, c, d]


def font(px):
    return ImageFont.truetype(FONT, int(px * S))


def glyph(d, kind, cx, cy, r, color):
    if kind == "diamond":
        pts = [P(cx, cy + r), P(cx + r * 0.75, cy), P(cx, cy - r), P(cx - r * 0.75, cy)]
        d.polygon(pts, fill=color)
        inner = [P(cx, cy + r * 0.45), P(cx + r * 0.33, cy), P(cx, cy - r * 0.45), P(cx - r * 0.33, cy)]
        d.polygon(inner, fill=(255, 255, 255, 90))
    elif kind == "sword":
        # клинок под 45°, гарда, рукоять
        ang = math.radians(45)
        ux, uy = math.cos(ang), math.sin(ang)
        vx, vy = -uy, ux
        def pt(a, b):
            return P(cx + ux * a + vx * b, cy + uy * a + vy * b)
        d.polygon([pt(r, 0), pt(r * 0.72, r * 0.2), pt(-r * 0.25, r * 0.2), pt(-r * 0.25, -r * 0.2), pt(r * 0.72, -r * 0.2)], fill=color)
        d.polygon([pt(-r * 0.25, r * 0.45), pt(-r * 0.36, r * 0.45), pt(-r * 0.36, -r * 0.45), pt(-r * 0.25, -r * 0.45)], fill=color)
        d.polygon([pt(-r * 0.36, r * 0.12), pt(-r * 0.85, r * 0.12), pt(-r * 0.85, -r * 0.12), pt(-r * 0.36, -r * 0.12)], fill=color)
    elif kind == "shield":
        pts = [P(cx - r * 0.8, cy + r * 0.8), P(cx + r * 0.8, cy + r * 0.8), P(cx + r * 0.8, cy + r * 0.05),
               P(cx, cy - r), P(cx - r * 0.8, cy + r * 0.05)]
        d.polygon(pts, fill=color)
        d.line([P(cx, cy + r * 0.7), P(cx, cy - r * 0.8)], fill=(255, 255, 255, 110), width=int(2.5 * S))
    elif kind == "flame":
        def poly(pts, k, col):
            d.polygon([P(cx + x * r * k, cy - r * 0.1 + y * r * k) for x, y in pts], fill=col)
        outer = [(0.05, 1.05), (0.28, 0.62), (0.52, 0.42), (0.6, 0.02), (0.5, -0.45), (0.22, -0.72),
                 (-0.05, -0.78), (-0.32, -0.68), (-0.55, -0.38), (-0.6, 0.0), (-0.45, 0.42), (-0.3, 0.22),
                 (-0.18, 0.62), (-0.32, 0.88), (0.0, 0.62)]
        inner = [(0.05, 0.55), (0.25, 0.15), (0.3, -0.25), (0.1, -0.55), (-0.15, -0.55), (-0.3, -0.25),
                 (-0.22, 0.1)]
        poly(outer, 1.0, color)
        poly(inner, 0.95, (255, 214, 120, 235))
    elif kind == "drop":
        pts = []
        for k in range(41):
            t = k / 40 * 2 * math.pi
            x, y = math.cos(t) * r * 0.72, math.sin(t) * r * 0.72
            if math.sin(t) > 0:
                y = y + (r * 1.15 - y) * math.sin(t) ** 3
                x = x * (1 - math.sin(t) ** 2 * 0.95)
            pts.append(P(cx + x, cy - r * 0.25 + y))
        d.polygon(pts, fill=color)
        d.ellipse([*P(cx - r * 0.32, cy - r * 0.2), *P(cx - r * 0.12, cy - r * 0.45)], fill=(255, 255, 255, 130))
    elif kind == "mountain":
        d.polygon([P(cx - r, cy - r * 0.7), P(cx - r * 0.25, cy + r * 0.75), P(cx + r * 0.2, cy - r * 0.05),
                   P(cx + r * 0.45, cy + r * 0.35), P(cx + r, cy - r * 0.7)], fill=color)
        d.polygon([P(cx - r * 0.25, cy + r * 0.75), P(cx - r * 0.45, cy + r * 0.38), P(cx - r * 0.05, cy + r * 0.38)],
                  fill=(255, 255, 255, 150))
    elif kind == "wind":
        w = int(3.2 * S)
        for k, (yy, ln) in enumerate(((0.45, 0.9), (0.0, 1.0), (-0.45, 0.7))):
            x0, x1 = cx - r * ln, cx + r * ln * 0.55
            d.line([P(x0, cy + r * yy), P(x1, cy + r * yy)], fill=color, width=w)
            rr = r * 0.22
            d.arc([*P(x1 - rr, cy + r * yy + rr * 2), *P(x1 + rr, cy + r * yy)], start=270, end=180, fill=color, width=w)
    elif kind == "sun":
        for k in range(12):
            a = k * math.pi / 6
            d.line([P(cx + math.cos(a) * r * 0.6, cy + math.sin(a) * r * 0.6),
                    P(cx + math.cos(a) * r, cy + math.sin(a) * r)], fill=color, width=int(3 * S))
        d.ellipse([*P(cx - r * 0.48, cy + r * 0.48), *P(cx + r * 0.48, cy - r * 0.48)], fill=color)
    elif kind == "moon":
        d.ellipse([*P(cx - r * 0.85, cy + r * 0.85), *P(cx + r * 0.85, cy - r * 0.85)], fill=color)
        bg = (0, 0, 0, 0)
        return ("moon_cut", (cx + r * 0.38, cy + r * 0.22, r * 0.72))
    elif kind == "star":
        pts = []
        for i in range(10):
            a = math.pi / 2 + i * math.pi / 5
            rr = r if i % 2 == 0 else r * 0.42
            pts.append(P(cx + math.cos(a) * rr, cy + math.sin(a) * rr))
        d.polygon(pts, fill=color)


def small_icon(d, kind, cx, cy, r, color):
    glyph(d, kind, cx, cy, r, color)


def rounded(d, b, radius, **kw):
    d.rounded_rectangle(b, radius=radius * S, **kw)


def save(img, name):
    img = img.resize((W * OUT_SCALE, H * OUT_SCALE), Image.LANCZOS)
    path = os.path.join(IMG, name + ".png")
    img.save(path)
    print("written", path)


def card_frame(element, kind):
    head, art_bg, icon = ELEMENTS[element]
    img = Image.new("RGBA", (W * S, H * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img, "RGBA")

    # корпус: тёмный кант + цветная рамка стихии + пергамент
    rounded(d, box(-56, -78, 56, 78), 9, fill=INK)
    rounded(d, box(-53, -75, 53, 75), 7, fill=head)
    rounded(d, box(-50, -72, 50, 46), 4, fill=PARCHMENT)

    # вид карты в шапке справа
    d.text(P(48, 61), KIND_LABEL[kind], font=font(8.5), anchor="rm", fill=(255, 255, 255, 240))

    # окно арта со значком стихии
    rounded(d, box(-47, -3, 47, 44), 3, fill=art_bg)
    cut = glyph(d, icon, 0, 21, 19, head + (235,))
    if cut:  # полумесяц: вырезаем круг цветом фона окна
        _, (mx, my, mr) = cut
        d.ellipse([*P(mx - mr, my + mr), *P(mx + mr, my - mr)], fill=art_bg)
    if kind == "spell":
        glyph(d, "star", 36, 34, 8, (122, 70, 176, 230))

    # плашка имени
    rounded(d, box(-50, -28, 50, -6), 2, fill=(255, 255, 255))
    d.line([P(-50, -28), P(50, -28)], fill=head + (160,), width=S)

    if kind == "spell":
        rounded(d, box(-47, -70, 47, -32), 3, fill=art_bg)        # поле текста эффекта
    elif kind == "attack":
        rounded(d, box(-34, -70, 34, -35), 7, fill=ATK_RED)       # бейдж ATK
        small_icon(d, "sword", -21, -53, 10, (255, 255, 255, 210))
    else:
        rounded(d, box(-34, -70, 34, -35), 7, fill=DEF_BLUE)      # бейдж прочности
        small_icon(d, "shield", -21, -53, 9, (255, 255, 255, 210))

    # монета MT поверх шапки
    cx, cy, r = -36, 52, 20
    d.ellipse([*P(cx - r, cy + r), *P(cx + r, cy - r)], fill=GOLD_DARK)
    d.ellipse([*P(cx - r + 2.5, cy + r - 2.5), *P(cx + r - 2.5, cy - r + 2.5)], fill=GOLD)
    d.text(P(cx, cy - 13.5), "MT", font=font(6.5), fill=GOLD_DARK, anchor="mm")
    save(img, "frame_%s_%s" % (element, kind))


def card_back():
    img = Image.new("RGBA", (W * S, H * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img, "RGBA")
    rounded(d, box(-56, -78, 56, 78), 9, fill=INK)
    rounded(d, box(-52, -74, 52, 74), 7, fill=(31, 42, 70))
    # ромбовая сетка
    for k in range(-12, 13):
        d.line([P(-52, k * 12 - 52), P(52, k * 12 + 52)], fill=(255, 255, 255, 18), width=S)
        d.line([P(-52, k * 12 + 52), P(52, k * 12 - 52)], fill=(255, 255, 255, 18), width=S)
    rounded(d, box(-46, -68, 46, 68), 5, outline=GOLD + (200,), width=int(1.5 * S))
    d.ellipse([*P(-27, 27), *P(27, -27)], fill=(31, 42, 70), outline=GOLD, width=int(2 * S))
    d.text(P(0, 1), "21", font=font(24), fill=GOLD, anchor="mm")
    d.text(P(0, -54), "SPELLJACK", font=font(8), fill=GOLD + (220,), anchor="mm")
    save(img, "back")


def table_top():
    """Сукно 3D-стола: текстура верхней грани (стол 11 x 7 м, 200 px на метр).
    Разметка совпадает с зонами в scripts/scene/board.gd (координаты X/Z, метры)."""
    PPM = 200
    TW, TD = 11.0, 7.0
    w, h = int(TW * PPM), int(TD * PPM)
    img = Image.new("RGB", (w, h))
    px = img.load()
    cx, cy = w / 2, h / 2
    for y in range(h):
        for x in range(w):
            t = min(1.0, math.hypot((x - cx) / (w * 0.6), (y - cy) / (h * 0.6)))
            t = t * t
            n = ((x * 7919 + y * 104729) % 13) - 6  # «ворс» сукна
            px[x, y] = (int(28 * (1 - t) + 14 * t) + n // 3, int(80 * (1 - t) + 42 * t) + n // 2,
                        int(56 * (1 - t) + 30 * t) + n // 3)
    d = ImageDraw.Draw(img, "RGBA")

    def zone(x0, z0, x1, z1, color, width=4):
        # мировые X (−5.5..5.5) и Z (−3.5..3.5) -> пиксели
        d.rounded_rectangle([(x0 + TW / 2) * PPM, (z0 + TD / 2) * PPM, (x1 + TW / 2) * PPM, (z1 + TD / 2) * PPM],
                            radius=int(0.18 * PPM), outline=color, width=width)

    gold, blue = (255, 230, 160, 70), (150, 200, 255, 80)
    zone(-4.35, 1.74, 4.35, 3.42, gold)    # стол игрока (атаки, заклинания) — у края
    zone(-4.35, -3.42, 4.35, -1.74, gold)  # стол бота
    zone(-2.25, 0.08, 2.25, 1.48, blue)    # щиты игрока — впереди, к центру
    zone(-2.25, -1.48, 2.25, -0.08, blue)  # щиты бота
    zone(4.45, 0.3, 5.48, 1.7, gold)       # сброс
    img.save(os.path.join(IMG, "table_top.png"))
    print("written table_top.png")


if __name__ == "__main__":
    for el in ELEMENTS:
        for kind in KIND_LABEL:
            card_frame(el, kind)
    card_back()
    table_top()
