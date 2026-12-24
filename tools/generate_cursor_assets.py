"""Generate eight transparent medieval cursor PNGs and a labelled 2x4 UI sprite sheet."""
from __future__ import annotations

import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont


ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets" / "cursors"
ICONS = OUT / "icons"
S = 4
SIZE = 256 * S
OUT.mkdir(parents=True, exist_ok=True)
ICONS.mkdir(parents=True, exist_ok=True)


def rgba(value: str, alpha: int = 255) -> tuple[int, int, int, int]:
    value = value.lstrip("#")
    return (int(value[0:2], 16), int(value[2:4], 16), int(value[4:6], 16), alpha)


INK = rgba("1c130e")
STEEL_L = rgba("edf3f6")
STEEL_M = rgba("9badba")
STEEL_D = rgba("415565")
GOLD_L = rgba("ffe8a3")
GOLD_M = rgba("dbad4f")
GOLD_D = rgba("7c4d19")


def canvas() -> Image.Image:
    return Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))


def px(points):
    return [(int(round(x * S)), int(round(y * S))) for x, y in points]


def pbox(box):
    return tuple(int(round(v * S)) for v in box)


def polygon(layer, points, fill=None, outline=None, width=1.2):
    d = ImageDraw.Draw(layer)
    pts = px(points)
    if fill is not None:
        d.polygon(pts, fill=fill)
    if outline is not None:
        d.line(pts + [pts[0]], fill=outline, width=max(1, int(round(width * S))), joint="curve")


def gradient_polygon(layer, points, left, right, vertical=False):
    mask = Image.new("L", (SIZE, SIZE), 0)
    ImageDraw.Draw(mask).polygon(px(points), fill=255)
    bbox = mask.getbbox()
    if not bbox:
        return
    x0, y0, x1, y1 = bbox
    w, h = x1 - x0, y1 - y0
    a = np.array(left, dtype=np.float32)
    b = np.array(right, dtype=np.float32)
    ramp = np.linspace(0.0, 1.0, max(1, h if vertical else w), dtype=np.float32)
    if vertical:
        ramp = ramp[:, None]
        arr = a[None, None, :] * (1.0 - ramp[:, :, None]) + b[None, None, :] * ramp[:, :, None]
        arr = np.repeat(arr, w, axis=1)
    else:
        ramp = ramp[None, :]
        arr = a[None, None, :] * (1.0 - ramp[:, :, None]) + b[None, None, :] * ramp[:, :, None]
        arr = np.repeat(arr, h, axis=0)
    tile = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    tile.paste(Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA"), (x0, y0))
    tile.putalpha(mask)
    layer.alpha_composite(tile)


def gradient_rrect(layer, box, radius, left, right, vertical=False, outline=None, width=1.5):
    mask = Image.new("L", (SIZE, SIZE), 0)
    ImageDraw.Draw(mask).rounded_rectangle(pbox(box), radius=int(radius * S), fill=255)
    bbox = mask.getbbox()
    if not bbox:
        return
    x0, y0, x1, y1 = bbox
    w, h = x1 - x0, y1 - y0
    a = np.array(left, dtype=np.float32)
    b = np.array(right, dtype=np.float32)
    ramp = np.linspace(0.0, 1.0, max(1, h if vertical else w), dtype=np.float32)
    if vertical:
        ramp = ramp[:, None]
        arr = a[None, None, :] * (1.0 - ramp[:, :, None]) + b[None, None, :] * ramp[:, :, None]
        arr = np.repeat(arr, w, axis=1)
    else:
        ramp = ramp[None, :]
        arr = a[None, None, :] * (1.0 - ramp[:, :, None]) + b[None, None, :] * ramp[:, :, None]
        arr = np.repeat(arr, h, axis=0)
    tile = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    tile.paste(Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA"), (x0, y0))
    tile.putalpha(mask)
    layer.alpha_composite(tile)
    if outline is not None:
        ImageDraw.Draw(layer).rounded_rectangle(pbox(box), radius=int(radius * S), outline=outline, width=max(1, int(width * S)))


def ellipse(layer, box, fill=None, outline=None, width=1.2):
    ImageDraw.Draw(layer).ellipse(pbox(box), fill=fill, outline=outline, width=max(1, int(width * S)))


def line(layer, points, fill, width=1.5):
    ImageDraw.Draw(layer).line(px(points), fill=fill, width=max(1, int(round(width * S))), joint="curve")


def stroke(layer, points, fill, width, outline=INK, outline_extra=2.0):
    pts = px(points)
    d = ImageDraw.Draw(layer)
    if outline is not None:
        d.line(pts, fill=outline, width=max(1, int(round((width + outline_extra) * S))), joint="curve")
        for x, y in pts:
            r = (width + outline_extra) * S / 2
            d.ellipse((x - r, y - r, x + r, y + r), fill=outline)
    d.line(pts, fill=fill, width=max(1, int(round(width * S))), joint="curve")
    for x, y in pts:
        r = width * S / 2
        d.ellipse((x - r, y - r, x + r, y + r), fill=fill)


def glow(layer, center, radius, color, strength=150, blur=16):
    haze = canvas()
    x, y = center
    ImageDraw.Draw(haze).ellipse(pbox((x - radius, y - radius, x + radius, y + radius)), fill=(color[0], color[1], color[2], strength))
    haze = haze.filter(ImageFilter.GaussianBlur(blur * S))
    layer.alpha_composite(haze)


def sparkle(layer, x, y, radius, color=GOLD_L):
    pts = [(x, y - radius), (x + radius * 0.24, y - radius * 0.24), (x + radius, y), (x + radius * 0.24, y + radius * 0.24),
           (x, y + radius), (x - radius * 0.24, y + radius * 0.24), (x - radius, y), (x - radius * 0.24, y - radius * 0.24)]
    polygon(layer, pts, color)


def rotate(layer, angle, center=(128, 128)):
    return layer.rotate(angle, resample=Image.Resampling.BICUBIC, center=(center[0] * S, center[1] * S))


def rivet(layer, x, y, r=2.2, bright=GOLD_L, dark=GOLD_D):
    ellipse(layer, (x - r, y - r, x + r, y + r), dark)
    ellipse(layer, (x - r + 0.7, y - r + 0.7, x + r - 0.7, y + r - 0.7), bright)


def sword_layer(rusted=False):
    layer = canvas()
    blade = [(128, 9), (151, 59), (149, 157), (138, 169), (118, 169), (107, 157), (105, 59)]
    gradient_polygon(layer, [(132, 14), (151, 59), (149, 157), (139, 168), (128, 168)], STEEL_M if not rusted else rgba("9a8171"), STEEL_D if not rusted else rgba("49372f"))
    gradient_polygon(layer, blade, STEEL_L if not rusted else rgba("c0a28b"), STEEL_M if not rusted else rgba("776454"))
    polygon(layer, blade, None, INK, 2.0)
    line(layer, [(128, 18), (129, 70), (128, 158)], rgba("f7fbfd", 205) if not rusted else rgba("d6bca6", 150), 1.1)
    line(layer, [(116, 72), (116, 151)], rgba("344757", 160), 1.0)
    line(layer, [(140, 72), (140, 151)], rgba("263744", 180), 1.0)
    if rusted:
        for x, y, rx, ry in [(135, 92, 8, 12), (121, 122, 7, 10), (139, 139, 6, 9), (124, 60, 5, 8)]:
            ellipse(layer, (x - rx, y - ry, x + rx, y + ry), rgba("9a4b27", 110))
        line(layer, [(121, 91), (125, 99), (122, 110), (129, 117)], rgba("3e241b", 190), 2.0)
    guard = [(63, 162), (82, 157), (101, 163), (115, 171), (128, 170), (141, 171), (155, 163), (174, 157), (193, 162), (182, 181), (160, 180), (146, 185), (128, 188), (110, 185), (96, 180), (74, 181)]
    polygon(layer, guard, None, INK, 3.0)
    gradient_polygon(layer, guard, GOLD_L if not rusted else rgba("9c865f"), GOLD_D if not rusted else rgba("463020"))
    line(layer, [(73, 166), (101, 170), (126, 176), (155, 170), (184, 166)], rgba("fff0b2", 190) if not rusted else rgba("c6b18c", 120), 1.2)
    ellipse(layer, (120, 166, 136, 181), rgba("5a3415"), rgba("301b0c"))
    ellipse(layer, (122, 167, 133, 177), GOLD_L)
    gradient_rrect(layer, (117, 181, 139, 225), 5, rgba("7e4a2d") if not rusted else rgba("553b32"), rgba("24130e"), False, INK, 2.0)
    for y in range(188, 221, 7):
        line(layer, [(119, y), (137, y + 3)], rgba("c08a4f", 180) if not rusted else rgba("6d5245", 160), 1.3)
    ellipse(layer, (110, 218, 146, 246), rgba("301b0d"), INK, 1.7)
    ellipse(layer, (113, 220, 143, 243), GOLD_M)
    ellipse(layer, (118, 223, 138, 238), GOLD_L)
    if not rusted:
        polygon(layer, [(128, 222), (135, 230), (128, 239), (121, 230)], rgba("fa5f61"))
        line(layer, [(128, 223), (128, 238)], rgba("ffc4bf", 220), 1.0)
        ellipse(layer, (110, 218, 146, 246), None, INK, 1.5)
    return layer


def icon_normal():
    layer = canvas()
    glow(layer, (58, 58), 45, rgba("f6c86e"), 24, 15)
    layer.alpha_composite(rotate(sword_layer(), 45))
    return layer


def gauntlet_layer(grasp=False):
    layer = canvas()
    fingers = [(150, 82, 170, 130)] if not grasp else [(126, 38, 148, 123), (147, 56, 168, 126)]
    for x0, y0, x1, y1 in fingers:
        gradient_rrect(layer, (x0, y0, x1, y1), 11, STEEL_D, rgba("1f2931"), False, INK, 2.3)
        gradient_rrect(layer, (x0 + 4, y0 + 4, x1 - 4, y1 - 12), 8, STEEL_M, STEEL_D, False, None)
        line(layer, [(x0 + 2, y0 + 24), (x1 - 2, y0 + 24)], rgba("d9aa58", 230), 2.2)
        rivet(layer, (x0 + x1) / 2, y0 + 27, 1.8)
    stroke(layer, [(101, 121), (78, 106), (64, 83)] if not grasp else [(101, 120), (71, 102), (51, 74)], rgba("b2bac0") if not grasp else STEEL_M, 21)
    stroke(layer, [(101, 118), (80, 104), (67, 84)] if not grasp else [(101, 118), (73, 100), (54, 76)], rgba("dbe5eb") if not grasp else STEEL_L, 12, None, 0)
    line(layer, [(73, 104), (82, 95)], rgba("4a5c6b"), 2)
    line(layer, [(62, 85), (72, 86)], GOLD_M, 2.4)
    gradient_rrect(layer, (108, 17, 136, 125), 14, STEEL_D, rgba("293740"), False, INK, 2.5)
    gradient_rrect(layer, (111, 17, 134, 116), 12, STEEL_L, STEEL_M, False, None)
    if grasp:
        gradient_rrect(layer, (167, 72, 182, 131), 7, STEEL_M, STEEL_D, False, INK, 2.0)
    for y in (61, 88):
        line(layer, [(110, y + 6), (133, y - 2)], rgba("d6a449"), 3.0)
        rivet(layer, 121, y + 1, 2.0)
    palm = [(103, 105), (130, 100), (165, 108), (174, 140), (157, 154), (101, 148), (94, 126)]
    polygon(layer, palm, None, INK, 3.0)
    gradient_polygon(layer, palm, rgba("9fadb8"), rgba("344551"))
    for x, y in [(107, 119), (123, 124), (143, 123), (160, 127)]:
        ellipse(layer, (x - 8, y - 8, x + 8, y + 8), rgba("536673"), INK, 1.3)
        ellipse(layer, (x - 5, y - 5, x + 5, y + 5), GOLD_M)
        rivet(layer, x - 1, y - 1, 2.0)
    bracer = [(88, 141), (174, 141), (190, 231), (67, 231), (76, 166)]
    polygon(layer, bracer, None, INK, 3.0)
    gradient_polygon(layer, bracer, rgba("b6c1c8"), rgba("34434f"))
    gradient_polygon(layer, [(74, 168), (88, 145), (174, 145), (184, 171)], GOLD_L, GOLD_D)
    line(layer, [(82, 168), (177, 168)], rgba("4d2c12"), 2.0)
    gradient_rrect(layer, (67, 206, 190, 216), 4, GOLD_M, GOLD_D, False, INK, 1.6)
    line(layer, [(108, 173), (101, 204)], rgba("27353e", 200), 2.0)
    line(layer, [(148, 173), (155, 204)], rgba("e7eef2", 160), 2.0)
    line(layer, [(128, 177), (128, 202)], GOLD_L, 1.8)
    line(layer, [(118, 190), (128, 180), (138, 190), (128, 197)], rgba("f2c75b", 200), 1.5)
    for x, y in [(79, 155), (173, 155), (74, 219), (183, 219), (104, 176), (153, 176)]:
        rivet(layer, x, y, 2.2)
    return layer


def icon_hover():
    base = canvas()
    for x, y in [(109, 107), (130, 115), (151, 112), (91, 123)]:
        glow(base, (x, y), 13, rgba("ffd36a"), 85, 8)
    art = gauntlet_layer(False)
    for x, y in [(108, 107), (130, 115), (151, 112), (92, 123)]:
        ellipse(art, (x - 2, y - 2, x + 2, y + 2), GOLD_L)
    base.alpha_composite(rotate(art, 45))
    return base


def icon_attack():
    layer = canvas()
    for x, y, r, c in [(58, 57, 46, rgba("ff682c")), (190, 54, 34, rgba("ff9a3b")), (126, 131, 32, rgba("ff3b24"))]:
        glow(layer, (x, y), r, c, 95, 18)
    right = sword_layer().rotate(-45, resample=Image.Resampling.BICUBIC, center=(128 * S, 128 * S))
    layer.alpha_composite(right)
    layer.alpha_composite(rotate(sword_layer(), 45))
    glow(layer, (128, 132), 42, rgba("ff5b24"), 115, 16)
    for x, y, r, c in [(62, 47, 5, rgba("ffd569")), (80, 83, 3, rgba("ff8a3c")), (109, 62, 3.5, rgba("fff1b0")),
                       (157, 105, 2.6, rgba("ff9f43")), (181, 72, 2.2, rgba("ffcb6b")), (111, 153, 2.3, rgba("ffb451")),
                       (147, 146, 3.0, rgba("ff7e31")), (74, 170, 2.0, rgba("ffc566"))]:
        sparkle(layer, x, y, r, c)
    return layer


def icon_talk():
    layer = canvas()
    scroll = [(110, 118), (199, 108), (225, 285), (135, 305), (105, 270)]
    polygon(layer, scroll, None, rgba("2a1a10"), 4)
    gradient_polygon(layer, scroll, rgba("ecd8a5"), rgba("b58d59"))
    gradient_rrect(layer, (102, 113, 132, 302), 12, rgba("d3b47e"), rgba("6e4c2d"), False, rgba("362116"), 2.2)
    gradient_rrect(layer, (193, 105, 222, 289), 12, rgba("ecd6a1"), rgba("7b5835"), False, rgba("362116"), 2.2)
    for i, y in enumerate((151, 174, 197, 220, 243)):
        line(layer, [(145, y), (199 - (i % 2) * 14, y - 4)], rgba("6c4a2e", 175), 2.3)
    for i, y in enumerate((164, 186, 209, 231)):
        line(layer, [(148, y + 1), (175 - (i % 2) * 8, y)], rgba("765535", 130), 1.4)
    feather = [(201, 84), (225, 96), (238, 124), (228, 153), (204, 182), (184, 207), (191, 168), (190, 131)]
    polygon(layer, feather, None, rgba("34210f"), 2.5)
    gradient_polygon(layer, feather, rgba("f1e2bd"), rgba("9e6c3c"))
    line(layer, [(186, 207), (222, 97)], rgba("4c2c14"), 2.4)
    for x1, y1, x2, y2 in [(192, 184, 216, 141), (191, 159, 221, 116), (193, 140, 205, 109), (205, 183, 228, 141)]:
        line(layer, [(x1, y1), (x2, y2)], rgba("fff3ce", 180), 1.4)
    bubble = [(161, 62), (170, 45), (205, 40), (235, 51), (245, 72), (233, 91), (204, 97), (184, 96), (168, 103), (171, 86), (160, 77)]
    polygon(layer, bubble, None, rgba("2d1e14"), 3)
    gradient_polygon(layer, bubble, rgba("fff0bd"), rgba("d2a957"))
    for x in (186, 204, 222):
        ellipse(layer, (x - 4, 64, x + 4, 73), rgba("64401d"))
    hand = rotate(gauntlet_layer(False), 45)
    small = hand.resize((SIZE // 2, SIZE // 2), Image.Resampling.LANCZOS)
    layer.alpha_composite(small, (7 * S, 6 * S))
    return layer


def icon_grab():
    base = canvas()
    for x, y in [(58, 55), (101, 38), (171, 63), (67, 119)]:
        glow(base, (x, y), 14, rgba("ffd56a"), 82, 7)
    art = gauntlet_layer(True)
    base = rotate(art, 45)
    for x, y, r in [(58, 55, 8.5), (103, 37, 5.2), (169, 67, 4.2), (70, 119, 3.5)]:
        sparkle(base, x, y, r)
    ellipse(base, (75, 92, 91, 108), GOLD_M, GOLD_D, 1.5)
    ellipse(base, (78, 95, 86, 103), GOLD_L)
    return base


def icon_cast():
    layer = canvas()
    for x, y, r, c in [(63, 63, 48, rgba("49b8ff")), (120, 110, 27, rgba("97ddff")), (216, 198, 17, rgba("57afff"))]:
        glow(layer, (x, y), r, c, 105, 15)
    staff = canvas()
    gradient_rrect(staff, (120, 99, 137, 233), 7, rgba("83552f"), rgba("27150d"), False, rgba("1b110c"), 2.0)
    for y in (112, 146, 198, 222):
        gradient_rrect(staff, (116, y, 141, y + 9), 3, GOLD_L, GOLD_D, False, rgba("35200f"), 1.2)
    ellipse(staff, (111, 224, 146, 246), rgba("322217"), rgba("160d09"), 2)
    ellipse(staff, (118, 229, 139, 241), rgba("6dcaff"), rgba("1b4a74"), 1.2)
    claw = [(101, 97), (111, 86), (122, 98), (128, 111), (137, 96), (148, 86), (157, 99), (143, 117), (133, 122), (122, 122), (113, 116)]
    polygon(staff, claw, None, rgba("24150d"), 2.8)
    gradient_polygon(staff, claw, GOLD_L, GOLD_D)
    ellipse(staff, (119, 104, 137, 114), rgba("52bfff"), rgba("174b78"), 1.5)
    layer.alpha_composite(rotate(staff, 45))
    crystal = [(128, 10), (163, 62), (159, 102), (128, 119), (98, 102), (94, 62)]
    polygon(layer, crystal, None, rgba("102a45"), 3.0)
    gradient_polygon(layer, [(128, 11), (157, 63), (128, 73), (99, 63)], rgba("c5f3ff"), rgba("4fb7ff"))
    gradient_polygon(layer, [(99, 63), (128, 73), (128, 113), (103, 98)], rgba("66cfff"), rgba("1b66b5"))
    gradient_polygon(layer, [(128, 73), (157, 63), (154, 97), (128, 113)], rgba("2d91df"), rgba("102d6a"))
    line(layer, [(128, 11), (128, 73), (128, 112)], rgba("d1f7ff", 210), 1.4)
    line(layer, [(100, 64), (128, 73), (157, 64)], rgba("dcf8ff", 190), 1.4)
    line(layer, [(128, 35), (139, 53), (128, 68), (117, 53), (128, 35)], rgba("fff4bd"), 2.0)
    ellipse(layer, (125, 49, 131, 55), rgba("fffbd6"))
    for x, y, r, c in [(83, 74, 3.0, GOLD_L), (94, 42, 2.3, rgba("c1f3ff")), (168, 92, 2.7, rgba("9ce8ff")), (150, 120, 2.0, GOLD_L), (104, 133, 1.8, rgba("7ddaff"))]:
        sparkle(layer, x, y, r, c)
    return layer


def icon_wait():
    layer = canvas()
    glow(layer, (128, 124), 72, rgba("ffdb7d"), 32, 18)
    for x0 in (68, 176):
        gradient_rrect(layer, (x0, 47, x0 + 14, 220), 7, GOLD_L, rgba("5f3d19"), False, rgba("2b180c"), 2)
        ellipse(layer, (x0 - 3, 50, x0 + 17, 70), GOLD_M, rgba("2b180c"), 1.8)
        ellipse(layer, (x0 - 3, 193, x0 + 17, 213), GOLD_M, rgba("2b180c"), 1.8)
        glow(layer, (x0 + 7, 128), 4, rgba("ffe5a0"), 120, 4)
    glass = [(98, 70), (158, 70), (154, 102), (137, 125), (133, 137), (149, 157), (161, 191), (157, 213), (99, 213), (95, 191), (107, 157), (123, 137), (119, 125), (102, 102)]
    polygon(layer, glass, None, rgba("3b2619"), 3.2)
    gradient_polygon(layer, glass, rgba("bde7ee", 180), rgba("3b7184", 185))
    polygon(layer, [(108, 112), (148, 112), (134, 127), (123, 133), (117, 126)], GOLD_M)
    ellipse(layer, (112, 82, 138, 92), GOLD_M)
    ellipse(layer, (118, 78, 132, 87), GOLD_L)
    gradient_polygon(layer, [(101, 195), (122, 179), (134, 179), (155, 195), (151, 209), (106, 209)], GOLD_L, rgba("9e6e2c"), True)
    line(layer, [(128, 133), (128, 199)], GOLD_L, 1.8)
    for y in (143, 153, 164, 176):
        ellipse(layer, (127.2, y, 129.2, y + 2.0), GOLD_L)
    line(layer, [(107, 79), (112, 102), (124, 121)], rgba("f5fcff", 160), 2.0)
    line(layer, [(111, 187), (103, 202)], rgba("eafaff", 135), 1.8)
    for y0, y1 in ((39, 71), (208, 239)):
        gradient_rrect(layer, (67, y0, 189, y1), 10, GOLD_L, GOLD_D, True, rgba("27160b"), 2.8)
        gradient_rrect(layer, (78, y0 + 4, 178, y1 - 4), 6, rgba("deb25e"), rgba("75501f"), True, None)
        for x in (86, 106, 128, 150, 170):
            rivet(layer, x, (y0 + y1) / 2, 2.3)
        line(layer, [(76, y0 + 8), (180, y0 + 8)], rgba("fff0b0", 170), 1.2)
    ellipse(layer, (101, 40, 155, 50), rgba("fff0b5", 110))
    return layer


def icon_blocked():
    layer = canvas()
    glow(layer, (171, 85), 43, rgba("db332d"), 100, 16)
    layer.alpha_composite(rotate(sword_layer(rusted=True), 45))
    for a, b in [((63, 120), (176, 161)), ((85, 194), (205, 102))]:
        line(layer, [a, b], rgba("261915"), 11)
        line(layer, [a, b], rgba("827268"), 6.2)
        dx, dy = b[0] - a[0], b[1] - a[1]
        for i in range(8):
            t = (i + 0.5) / 8
            x, y = a[0] + dx * t, a[1] + dy * t
            angle = math.degrees(math.atan2(dy, dx))
            link = canvas()
            ellipse(link, (x - 13, y - 7, x + 13, y + 7), None, rgba("231714"), 5.8)
            ellipse(link, (x - 11, y - 5, x + 11, y + 5), None, rgba("92817a"), 3.0)
            if i % 2 == 0:
                ellipse(link, (x - 15, y - 8, x + 15, y + 8), None, rgba("8b7970"), 3.6)
                line(link, [(x - 15, y), (x - 22, y)], rgba("5a4a44"), 3.0)
                line(link, [(x + 15, y), (x + 22, y)], rgba("5a4a44"), 3.0)
            rotated = link.rotate(-angle, resample=Image.Resampling.BICUBIC, center=(x * S, y * S))
            layer.alpha_composite(rotated)
    polygon(layer, [(172, 57), (196, 99), (148, 99)], None, rgba("ff766b"), 4.0)
    line(layer, [(172, 68), (172, 85)], rgba("ffd0c3"), 4.2)
    ellipse(layer, (169, 89, 175, 95), rgba("ffe4d8"))
    return layer


BUILDERS = [
    ("normal", "NORMAL / DEFAULT", icon_normal, (0.174, 0.174)),
    ("hover", "HOVER / INTERACT", icon_hover, (0.132, 0.226)),
    ("attack", "ATTACK / COMBAT", icon_attack, (0.174, 0.174)),
    ("talk", "TALK / QUEST", icon_talk, (0.098, 0.129)),
    ("grab", "GRAB / LOOT", icon_grab, (0.42, 0.42)),
    ("cast", "CAST / MAGIC", icon_cast, (0.174, 0.174)),
    ("wait", "WAIT / BUSY", icon_wait, (0.5, 0.5)),
    ("blocked", "UNAVAILABLE / BLOCKED", icon_blocked, (0.174, 0.174)),
]


def compose_sheet(rendered):
    width, height = 1536, 864
    yy, xx = np.mgrid[0:height, 0:width]
    vignette = 1.0 - 0.15 * (((xx - width / 2) / (width / 2)) ** 2 + ((yy - height / 2) / (height / 2)) ** 2)
    base = np.zeros((height, width, 3), dtype=np.float32)
    base[:, :, 0] = 38 * vignette
    base[:, :, 1] = 29 * vignette
    base[:, :, 2] = 23 * vignette
    rng = np.random.default_rng(771)
    base += rng.normal(0, 1.15, (height, width, 1))
    sheet = Image.fromarray(np.clip(base, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
    d = ImageDraw.Draw(sheet)
    d.rounded_rectangle((12, 12, width - 13, height - 13), radius=24, outline=rgba("a27a44"), width=3)
    d.rounded_rectangle((19, 19, width - 20, height - 20), radius=19, outline=rgba("493323"), width=2)
    for cx, cy in ((27, 27), (width - 28, 27), (27, height - 28), (width - 28, height - 28)):
        d.ellipse((cx - 5, cy - 5, cx + 5, cy + 5), fill=rgba("d6aa62"), outline=rgba("3b2617"), width=2)
    font = ImageFont.truetype(r"C:\Windows\Fonts\georgiab.ttf", 18)
    small_font = ImageFont.truetype(r"C:\Windows\Fonts\georgiab.ttf", 16)
    for index, (key, label, _, _) in enumerate(BUILDERS):
        row, col = divmod(index, 4)
        x0, y0 = col * 384, row * 432
        d.rounded_rectangle((x0 + 12, y0 + 12, x0 + 372, y0 + 420), radius=20, fill=rgba("30251d"), outline=rgba("6d5236"), width=3)
        d.rounded_rectangle((x0 + 19, y0 + 19, x0 + 365, y0 + 413), radius=15, outline=rgba("473426"), width=2)
        for cx, cy in ((x0 + 29, y0 + 29), (x0 + 355, y0 + 29), (x0 + 29, y0 + 403), (x0 + 355, y0 + 403)):
            d.ellipse((cx - 3, cy - 3, cx + 3, cy + 3), fill=rgba("a98351"), outline=rgba("2a1b12"))
        icon = rendered[key].resize((246, 246), Image.Resampling.LANCZOS)
        sheet.alpha_composite(icon, (x0 + 69, y0 + 30))
        font_use = font if len(label) <= 19 else small_font
        text_box = d.textbbox((0, 0), label, font=font_use)
        text_w, text_h = text_box[2] - text_box[0], text_box[3] - text_box[1]
        banner_h = 39
        by = y0 + 360
        bx0 = x0 + (384 - min(300, text_w + 36)) // 2
        bx1 = bx0 + min(300, text_w + 36)
        d.rounded_rectangle((bx0, by, bx1, by + banner_h), radius=5, fill=rgba("d3b47e"), outline=rgba("3a2618"), width=3)
        d.rounded_rectangle((bx0 + 4, by + 4, bx1 - 4, by + banner_h - 4), radius=3, outline=rgba("8c693f"), width=1)
        tx = (bx0 + bx1) / 2 - text_w / 2
        ty = by + (banner_h - text_h) / 2 - text_box[1]
        d.text((tx, ty), label, font=font_use, fill=rgba("302017"))
    return sheet.convert("RGB")


def main():
    rendered = {}
    for key, label, builder, hotspot in BUILDERS:
        large = builder()
        rendered[key] = large
        large.resize((256, 256), Image.Resampling.LANCZOS).save(ICONS / f"{key}.png", optimize=True)
        print(f"{key:8s} hotspot={hotspot} bbox={large.getbbox()} label={label}")
    sheet = compose_sheet(rendered)
    sheet.save(OUT / "cursor_set_sheet.png", optimize=True)
    print("saved", OUT / "cursor_set_sheet.png", sheet.size)


if __name__ == "__main__":
    main()
