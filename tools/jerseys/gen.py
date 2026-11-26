# Volleyball Rush's story jerseys: classic shirt and pants templates (585x559), drawn here.
# (the owner, 2026-11-26: "if you dont find any that really fit, try to make your own jerseys
# like that", with a reference sheet of anime volleyball kits for the look.)
#
#   python tools/jerseys/gen.py [team ...]    -> tools/jerseys/out/<Team>_<WS|MB|SE>.png and _pants.png
#
# Each team is a style (the cut and its panels) and its colours; each player a number. The
# torso is drawn as one strip round the body (right side, front, left side, back) and each arm
# as one strip round the arm (front, inner, back, outer), so panels run on across the seams.
import os, sys, math
from PIL import Image, ImageDraw, ImageFont, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "out")
S = 4  # drawn at 4x, then scaled down
W, H = 585, 559
FONT = r"C:\Windows\Fonts\bahnschrift.ttf"

# the template's faces (x, y, w, h) at 1x
TORSO = {"R": (165, 74, 64, 128), "F": (231, 74, 128, 128), "L": (361, 74, 64, 128), "B": (427, 74, 128, 128)}
TORSO_UP, TORSO_DOWN = (231, 8, 128, 64), (231, 204, 128, 64)
# arms round from the front: front, inner, back, outer
RARM = {"F": (217, 355), "I": (151, 355), "B": (85, 355), "O": (19, 355)}
LARM = {"F": (308, 355), "I": (374, 355), "B": (440, 355), "O": (506, 355)}
RARM_UP, LARM_UP = (217, 289), (308, 289)
RARM_DOWN, LARM_DOWN = (217, 485), (308, 485)
TORSO_ORDER = [("R", 0), ("F", 64), ("L", 192), ("B", 256)]  # x in the strip
ARM_ORDER = [("F", 0), ("I", 64), ("B", 128), ("O", 192)]


def font(px, style="Bold Condensed"):
    f = ImageFont.truetype(FONT, px)
    try:
        f.set_variation_by_name(style)
    except Exception:
        pass
    return f


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(len(a)))


def rgba(c, a=255):
    return (c[0], c[1], c[2], a)


def vgrad(w, h, top, bottom, mid=None, bias=1.0):
    im = Image.new("RGBA", (w, h))
    px = im.load()
    for y in range(h):
        t = (y / max(1, h - 1)) ** bias
        c = lerp(top, bottom, t) if mid is None else (lerp(top, mid, t * 2) if t < 0.5 else lerp(mid, bottom, t * 2 - 1))
        for x in range(w):
            px[x, y] = rgba(c)
    return im


class Strip:
    """A strip at S scale: the torso (384x128) or an arm/leg (256x128) unwrapped."""

    def __init__(self, w, h=128):
        self.w, self.h = w * S, h * S
        self.im = Image.new("RGBA", (self.w, self.h), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.im)

    def poly(self, pts, c):
        self.d.polygon([(x * S, y * S) for x, y in pts], fill=c)

    def rect(self, x0, y0, x1, y1, c):
        self.d.rectangle([x0 * S, y0 * S, x1 * S - 1, y1 * S - 1], fill=c)

    def line(self, pts, c, w):
        self.d.line([(x * S, y * S) for x, y in pts], fill=c, width=int(w * S), joint="curve")

    def paste(self, im, x=0, y=0, mask=True):
        self.im.alpha_composite(im, (int(x * S), int(y * S))) if mask else self.im.paste(im, (int(x * S), int(y * S)))


def text_img(txt, px, color, stroke=0, stroke_color=None, style="Bold Condensed", track=0):
    f = font(px * S, style)
    pad = (stroke + 4) * S
    # measure
    widths = [f.getbbox(ch)[2] - f.getbbox(ch)[0] for ch in txt]
    total = sum(widths) + track * S * (len(txt) - 1)
    asc, desc = f.getmetrics()
    im = Image.new("RGBA", (int(total + pad * 2), int(asc + desc + pad * 2)), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    x = pad
    for ch, wd in zip(txt, widths):
        bx = f.getbbox(ch)[0]
        d.text((x - bx, pad), ch, font=f, fill=color, stroke_width=stroke * S, stroke_fill=stroke_color)
        x += wd + track * S
    return im.crop(im.getbbox())


def place_center(strip, im, cx, cy):
    strip.im.alpha_composite(im, (int(cx * S - im.width / 2), int(cy * S - im.height / 2)))


# ---------------------------------------------------------------------------------------------
# styles: each draws the torso strip, the arm strip (both arms alike) and the shorts' leg strip
# and torso, from a team's colours; the number goes on after
# ---------------------------------------------------------------------------------------------

def sleeve_mask(arm, length):
    """Cut an arm strip to a short sleeve `length` px long (the rest clear: skin shows)."""
    m = Image.new("L", arm.im.size, 0)
    ImageDraw.Draw(m).rectangle([0, 0, arm.w, int(length * S)], fill=255)
    a = arm.im.split()[3]
    arm.im.putalpha(Image.composite(a, m, m))


SLEEVE = 52  # how far down an arm a short sleeve reaches (of 128)
SHORTS = 60  # how far down a leg the shorts reach


def style_panels(t):
    """Reference 1: a dark body, the accent over the shoulders and in a slanted panel up the
    side, a V-neck in the accent, two thin stripes round the sleeve hem."""
    body, acc, trim = t["body"], t["accent"], t.get("trim", t["accent"])
    tor = Strip(384)
    tor.paste(vgrad(tor.w, tor.h, lerp(body, (255, 255, 255), 0.06), lerp(body, (0, 0, 0), 0.25)))
    # side panels: from the hem at the side seam, slanting up into the front and back
    # (centred on each side seam, reaching well into the front and the back; the right side's
    # wraps past the strip's end onto the back)
    for c in (32, 224, 32 + 384):
        tor.poly([(c - 58, 128), (c + 58, 128), (c + 20, 52), (c, 26), (c - 20, 52)], rgba(acc))
    # shoulder yoke: across the top of the front and back from the sleeve seams
    for fx in (64, 256):
        tor.poly([(fx, 0), (fx + 34, 0), (fx + 18, 22), (fx, 30)], rgba(acc))
        tor.poly([(fx + 128, 0), (fx + 94, 0), (fx + 110, 22), (fx + 128, 30)], rgba(acc))
    tor.poly([(0, 0), (64, 0), (64, 30), (0, 30)], rgba(acc))
    tor.poly([(192, 0), (256, 0), (256, 30), (192, 30)], rgba(acc))
    # V-neck
    tor.line([(64 + 40, -2), (64 + 64, 26), (64 + 88, -2)], rgba(trim), 5)
    tor.line([(256 + 46, -2), (256 + 64, 8), (256 + 82, -2)], rgba(trim), 4)
    arm = Strip(256)
    arm.paste(vgrad(arm.w, arm.h, lerp(body, (255, 255, 255), 0.06), lerp(body, (0, 0, 0), 0.2)))
    arm.rect(0, 0, 256, 34, rgba(acc))  # the yoke runs on over the sleeve
    arm.poly([(0, 34), (256, 34), (256, 40), (0, 40)], rgba(lerp(acc, (0, 0, 0), 0.25)))
    for y in (SLEEVE - 9, SLEEVE - 4):
        arm.rect(0, y, 256, y + 2.5, rgba(trim))
    sleeve_mask(arm, SLEEVE)
    leg = Strip(256)
    leg.paste(vgrad(leg.w, leg.h, body, lerp(body, (0, 0, 0), 0.2)))
    leg.rect(212, 0, 236, SHORTS, rgba(acc))  # a stripe down the outer side
    return tor, arm, leg, {"num": acc, "numStroke": None, "upper": acc}


def style_fade(t):
    """References 2, 6 and Dongha's: the colour fades top to bottom, slashed streaks over the
    lower half, piping down the sides, trim at the collar and cuffs."""
    top, bottom, trim = t["top"], t["bottom"], t["trim"]
    mid = t.get("mid")
    tor = Strip(384)
    tor.paste(vgrad(tor.w, tor.h, top, bottom, mid, t.get("bias", 1.3)))
    # streaks: long slanted blades, a shade off the fade, over the lower body
    streak = Image.new("RGBA", (tor.w, tor.h), (0, 0, 0, 0))
    sd = ImageDraw.Draw(streak)
    blades = [(-10, 120, 70, 60), (40, 128, 120, 70), (90, 118, 150, 66), (150, 128, 230, 64), (205, 124, 280, 70), (260, 128, 340, 58), (320, 126, 392, 64)]
    for x0, y0, x1, y1 in blades:
        pts = [(x0, y0), (x1, y1), (x1 + 10, y1 + 3), (x0 + 22, y0 + 6)]
        sd.polygon([(x * S, y * S) for x, y in pts], fill=rgba(t.get("streak", lerp(bottom, (255, 255, 255), 0.18)), 110))
    tor.paste(streak.filter(ImageFilter.GaussianBlur(S)))
    # side piping
    for sx in (32, 224):
        tor.rect(sx - 1.5, 30, sx + 1.5, 128, rgba(trim))
    collar = t.get("collar", "v")
    if collar == "zip":
        tor.poly([(64 + 50, 0), (64 + 78, 0), (64 + 64, 30)], rgba(lerp(top, (0, 0, 0), 0.55)))
        tor.line([(64 + 50, -1), (64 + 64, 30), (64 + 78, -1)], rgba(trim), 3)
        tor.rect(64 + 46, 0, 64 + 82, 5, rgba(trim))
    else:
        tor.line([(64 + 42, -2), (64 + 64, 22), (64 + 86, -2)], rgba(trim), 5)
        tor.line([(64 + 42, 3), (64 + 64, 27), (64 + 86, 3)], rgba(t.get("trim2", trim)), 2)
    tor.line([(256 + 46, -2), (256 + 64, 8), (256 + 82, -2)], rgba(trim), 4)
    if t.get("shoulderStripe"):  # a thin stripe from collar to sleeve (reference 2)
        c = rgba(t["shoulderStripe"])
        tor.line([(64 + 44, 1), (64, 12)], c, 2.5)
        tor.line([(64 + 84, 1), (64 + 128, 12)], c, 2.5)
        tor.line([(0, 12), (64, 12)], c, 2.5)
        tor.line([(192, 12), (256, 12)], c, 2.5)
    arm = Strip(256)
    arm.paste(vgrad(arm.w, arm.h, top, lerp(top, bottom, 0.35)))
    if t.get("shoulderStripe"):
        arm.rect(0, 10, 256, 12.5, rgba(t["shoulderStripe"]))
    arm.rect(0, SLEEVE - 5, 256, SLEEVE, rgba(trim))
    sleeve_mask(arm, SLEEVE)
    leg = Strip(256)
    leg.paste(vgrad(leg.w, leg.h, t.get("shorts", bottom), lerp(t.get("shorts", bottom), (0, 0, 0), 0.2)))
    leg.rect(222, 0, 230, SHORTS, rgba(trim))
    leg.rect(214, 0, 220, SHORTS, rgba(t.get("trim2", trim)))
    return tor, arm, leg, {"num": t.get("num", bottom), "numStroke": t.get("numStroke"), "upper": top}


def style_cloud(t):
    """Reference 3: a plain light shirt under a coloured collar band with gold cloud scrolls;
    coloured shorts with a gold cloud at the hem."""
    body, band, gold = t["body"], t["band"], t["gold"]
    tor = Strip(384)
    tor.paste(vgrad(tor.w, tor.h, body, lerp(body, (0, 0, 0), 0.08)))
    # the band: a yoke round the neck and over the shoulders, scalloped at its lower edge
    yoke = Image.new("RGBA", (tor.w, tor.h), (0, 0, 0, 0))
    yd = ImageDraw.Draw(yoke)
    def scallops(x0, x1, y, r):
        n = max(1, int((x1 - x0) / (r * 2)))
        step = (x1 - x0) / n
        for i in range(n):
            cx = x0 + step * (i + 0.5)
            yd.ellipse([(cx - step / 2) * S, (y - r) * S, (cx + step / 2) * S, (y + r) * S], fill=rgba(band))
    yd.rectangle([0, 0, tor.w, 20 * S], fill=rgba(band))
    scallops(0, 384, 20, 8)
    tor.paste(yoke)
    # gold scroll line along the scallops
    for i in range(24):
        cx = i * 16 + 8
        tor.d.arc([(cx - 8) * S, 12 * S, (cx + 8) * S, 28 * S], 0, 180, fill=rgba(gold), width=int(1.6 * S))
        tor.d.arc([(cx - 4) * S, 8 * S, (cx + 4) * S, 16 * S], 180, 360, fill=rgba(gold), width=int(1.3 * S))
    # a pointed shirt collar at the front
    tor.poly([(64 + 46, 0), (64 + 64, 14), (64 + 82, 0), (64 + 76, 0), (64 + 64, 8), (64 + 52, 0)], rgba(body))
    tor.line([(64 + 44, 0), (64 + 64, 16), (64 + 84, 0)], rgba(gold), 1.6)
    arm = Strip(256)
    arm.paste(vgrad(arm.w, arm.h, body, lerp(body, (0, 0, 0), 0.06)))
    arm.rect(0, 0, 256, 14, rgba(band))
    sleeve_mask(arm, SLEEVE + 4)
    leg = Strip(256)
    leg.paste(vgrad(leg.w, leg.h, band, lerp(band, (0, 0, 0), 0.25)))
    for cx in (40, 170):  # a cloud scroll near the hem, front and back
        y = SHORTS - 16
        for dx, r in ((-12, 7), (0, 10), (12, 7)):
            leg.d.arc([(cx + dx - r) * S, (y - r) * S, (cx + dx + r) * S, (y + r) * S], 180, 360, fill=rgba(gold), width=int(1.8 * S))
        leg.line([(cx - 22, y), (cx + 22, y)], rgba(gold), 1.8)
        leg.d.arc([(cx + 14) * S, (y - 2) * S, (cx + 26) * S, (y + 10) * S], 270, 90, fill=rgba(gold), width=int(1.8 * S))
    return tor, arm, leg, {"num": t.get("num", band), "numStroke": t.get("numStroke"), "upper": band}


def style_stripe(t):
    """Reference 4: a dark shirt, a crew collar and cuffs in the accent, two stripes from the
    shoulders straight down the front; a stripe down the shorts."""
    body, acc = t["body"], t["accent"]
    tor = Strip(384)
    tor.paste(vgrad(tor.w, tor.h, lerp(body, (255, 255, 255), 0.05), lerp(body, (0, 0, 0), 0.2)))
    for x in (64 + 22, 64 + 100):
        tor.rect(x, 0, x + 6, 128, rgba(acc))
    for x in (256 + 22, 256 + 100):
        tor.rect(x, 0, x + 6, 128, rgba(acc))
    tor.rect(30, 0, 34, 128, rgba(lerp(body, (255, 255, 255), 0.12)))  # side seams
    tor.rect(222, 0, 226, 128, rgba(lerp(body, (255, 255, 255), 0.12)))
    # crew neck
    tor.d.chord([(64 + 40) * S, -18 * S, (64 + 88) * S, 14 * S], 0, 180, fill=rgba(acc))
    tor.d.chord([(64 + 45) * S, -18 * S, (64 + 83) * S, 9 * S], 0, 180, fill=rgba(lerp(body, (0, 0, 0), 0.4)))
    tor.d.chord([(256 + 42) * S, -10 * S, (256 + 86) * S, 6 * S], 0, 180, fill=rgba(acc))
    arm = Strip(256)
    arm.paste(vgrad(arm.w, arm.h, body, lerp(body, (0, 0, 0), 0.15)))
    arm.rect(0, SLEEVE - 7, 256, SLEEVE, rgba(acc))
    sleeve_mask(arm, SLEEVE)
    leg = Strip(256)
    leg.paste(vgrad(leg.w, leg.h, body, lerp(body, (0, 0, 0), 0.2)))
    leg.rect(216, 0, 232, SHORTS, rgba(acc))  # down the outer side
    return tor, arm, leg, {"num": t.get("num", (240, 240, 240)), "numStroke": None, "upper": body}


def style_name(t):
    """Reference 5: a dark shirt with the team's name across the chest over the number, a
    ribbed V-neck in two colours, a stripe down each side."""
    body, acc, rib = t["body"], t["accent"], t.get("rib", (150, 150, 150))
    tor = Strip(384)
    tor.paste(vgrad(tor.w, tor.h, lerp(body, (255, 255, 255), 0.05), lerp(body, (0, 0, 0), 0.25)))
    for sx in (32, 224):
        tor.rect(sx - 4, 0, sx + 4, 128, rgba(acc))
        tor.rect(sx - 1, 0, sx + 1, 128, rgba(lerp(acc, (0, 0, 0), 0.4)))
    tor.line([(64 + 38, -3), (64 + 64, 30), (64 + 90, -3)], rgba(rib), 6)
    tor.line([(64 + 38, -3), (64 + 64, 30), (64 + 90, -3)], rgba(acc), 2)
    tor.line([(256 + 44, -2), (256 + 64, 10), (256 + 84, -2)], rgba(rib), 5)
    name = text_img(t["name"], 21, rgba(acc), track=0.5)
    scale = min(1.0, (112 * S) / name.width)
    if scale < 1:
        name = name.resize((int(name.width * scale), int(name.height * scale)), Image.LANCZOS)
    place_center(tor, name, 64 + 64, 46)
    arm = Strip(256)
    arm.paste(vgrad(arm.w, arm.h, body, lerp(body, (0, 0, 0), 0.15)))
    arm.rect(0, SLEEVE - 6, 256, SLEEVE - 3, rgba(rib))
    arm.rect(0, SLEEVE - 3, 256, SLEEVE, rgba(acc))
    sleeve_mask(arm, SLEEVE)
    leg = Strip(256)
    leg.paste(vgrad(leg.w, leg.h, body, lerp(body, (0, 0, 0), 0.2)))
    leg.rect(216, 0, 224, SHORTS, rgba(acc))
    leg.rect(226, 0, 230, SHORTS, rgba(rib))
    return tor, arm, leg, {"num": acc, "numStroke": None, "upper": body, "numY": 82, "numPx": 54}


def style_bolt(t):
    """The Storm's own: black, a jagged lightning band slashing across the chest and back in
    yellow, yellow sleeves' edges."""
    body, acc = t["body"], t["accent"]
    tor = Strip(384)
    tor.paste(vgrad(tor.w, tor.h, lerp(body, (255, 255, 255), 0.06), lerp(body, (0, 0, 0), 0.3)))
    bolt = [(0, 30), (70, 22), (96, 40), (150, 24), (176, 48), (230, 30), (262, 46), (320, 28), (350, 44), (384, 34)]
    lower = [(x, y + 12) for x, y in reversed(bolt)]
    tor.poly(bolt + lower, rgba(acc))
    tor.poly([(x, y + 13) for x, y in bolt] + [(x, y + 16) for x, y in reversed(bolt)], rgba(lerp(acc, (0, 0, 0), 0.4)))
    tor.line([(64 + 44, -2), (64 + 64, 18), (64 + 84, -2)], rgba(acc), 4)
    tor.line([(256 + 46, -2), (256 + 64, 8), (256 + 82, -2)], rgba(acc), 4)
    arm = Strip(256)
    arm.paste(vgrad(arm.w, arm.h, body, lerp(body, (0, 0, 0), 0.15)))
    arm.poly([(0, 6), (60, 2), (80, 12), (140, 4), (170, 14), (256, 6), (256, 14), (170, 22), (140, 12), (80, 20), (60, 10), (0, 14)], rgba(acc))
    arm.rect(0, SLEEVE - 4, 256, SLEEVE, rgba(acc))
    sleeve_mask(arm, SLEEVE)
    leg = Strip(256)
    leg.paste(vgrad(leg.w, leg.h, body, lerp(body, (0, 0, 0), 0.2)))
    leg.poly([(222, 0), (236, 0), (228, 24), (240, 24), (220, SHORTS), (226, 32), (214, 32)], rgba(acc))
    return tor, arm, leg, {"num": t.get("num", (245, 245, 245)), "numStroke": acc, "upper": body, "numY": 76}


def style_split(t):
    """Reference 7 (the white-and-blue #9): one upper quarter of the front in the light colour,
    the rest the dark one fading lighter, a band collar; the shorts swept with a light slash."""
    dark, light, trim = t["dark"], t["light"], t.get("trim", t["dark"])
    tor = Strip(384)
    tor.paste(vgrad(tor.w, tor.h, dark, lerp(dark, (255, 255, 255), 0.22)))
    # the light block: the wearer's right shoulder and chest (the strip's front-left), over the side
    tor.poly([(0, 0), (64 + 58, 0), (64 + 58, 46), (64 + 40, 50), (0, 50)], rgba(light))
    tor.poly([(256 + 70, 0), (384, 0), (384, 50), (256 + 70, 50)], rgba(light))
    # light slivers low on the sides
    for sx in (16, 208):
        tor.poly([(sx, 128), (sx + 10, 78), (sx + 18, 82), (sx + 12, 128)], rgba(lerp(light, dark, 0.25)))
    # band collar
    tor.rect(64 + 46, 0, 64 + 82, 5, rgba(light))
    tor.rect(64 + 48, 4, 64 + 80, 6, rgba(trim))
    arm = Strip(256)
    arm.paste(vgrad(arm.w, arm.h, dark, lerp(dark, (0, 0, 0), 0.1)))
    larm = Strip(256)  # the right arm's sleeve is light (it carries on the block)
    larm.paste(vgrad(larm.w, larm.h, light, lerp(light, (0, 0, 0), 0.06)))
    for a in (arm, larm):
        a.rect(0, SLEEVE - 6, 256, SLEEVE, rgba(dark if a is larm else light))
        sleeve_mask(a, SLEEVE)
    leg = Strip(256)
    leg.paste(vgrad(leg.w, leg.h, dark, lerp(dark, (0, 0, 0), 0.15)))
    leg.poly([(-4, SHORTS - 4), (70, 20), (90, 14), (30, SHORTS - 2)], rgba(light))
    leg.poly([(150, SHORTS), (230, 26), (250, 22), (180, SHORTS)], rgba(light))
    return tor, arm, leg, {"num": light, "numStroke": None, "upper": dark, "rightArm": larm, "underline": light}


def style_raglan(t):
    """The raglan cut (seen across the cast's banners): sleeves in the second colour running up
    to the collar in a slant, a light body, a panel down each side."""
    body, sleeve, trim = t["body"], t["sleeve"], t.get("trim", t["sleeve"])
    tor = Strip(384)
    tor.paste(vgrad(tor.w, tor.h, body, lerp(body, (0, 0, 0), 0.1)))
    for fx in (64, 256):  # the raglan wedges from each armhole up to the collar
        tor.poly([(fx, 0), (fx + 44, 0), (fx, 40)], rgba(sleeve))
        tor.poly([(fx + 128, 0), (fx + 84, 0), (fx + 128, 40)], rgba(sleeve))
    tor.rect(0, 0, 64, 40, rgba(sleeve))
    tor.rect(192, 0, 256, 40, rgba(sleeve))
    for sx in (32, 224):  # a side panel down from the armpit
        tor.rect(sx - 6, 40, sx + 6, 128, rgba(sleeve))
    tor.line([(64 + 46, -2), (64 + 64, 16), (64 + 82, -2)], rgba(trim), 4)
    arm = Strip(256)
    arm.paste(vgrad(arm.w, arm.h, sleeve, lerp(sleeve, (0, 0, 0), 0.12)))
    arm.rect(0, SLEEVE - 5, 256, SLEEVE, rgba(body))
    sleeve_mask(arm, SLEEVE)
    leg = Strip(256)
    leg.paste(vgrad(leg.w, leg.h, t.get("shorts", sleeve), lerp(t.get("shorts", sleeve), (0, 0, 0), 0.18)))
    leg.rect(218, 0, 230, SHORTS, rgba(body))
    return tor, arm, leg, {"num": t.get("num", sleeve), "numStroke": t.get("numStroke"), "upper": sleeve}


def style_hoop(t):
    """Two bands round the chest and the sleeves, riveted: a works team's kit."""
    body, band, trim = t["body"], t["band"], t.get("trim", t["band"])
    tor = Strip(384)
    tor.paste(vgrad(tor.w, tor.h, lerp(body, (255, 255, 255), 0.05), lerp(body, (0, 0, 0), 0.25)))
    tor.rect(0, 26, 384, 40, rgba(band))
    tor.rect(0, 44, 384, 48, rgba(band))
    for x in range(4, 384, 16):  # rivets along the top band
        tor.d.ellipse([(x - 1.6) * S, 31.4 * S, (x + 1.6) * S, 34.6 * S], fill=rgba(lerp(band, (0, 0, 0), 0.45)))
    tor.line([(64 + 44, -2), (64 + 64, 14), (64 + 84, -2)], rgba(trim), 4)
    arm = Strip(256)
    arm.paste(vgrad(arm.w, arm.h, body, lerp(body, (0, 0, 0), 0.15)))
    arm.rect(0, 26, 256, 40, rgba(band))
    arm.rect(0, SLEEVE - 4, 256, SLEEVE, rgba(trim))
    sleeve_mask(arm, SLEEVE)
    leg = Strip(256)
    leg.paste(vgrad(leg.w, leg.h, t.get("shorts", body), lerp(t.get("shorts", body), (0, 0, 0), 0.2)))
    leg.rect(0, SHORTS - 8, 256, SHORTS - 4, rgba(band))
    return tor, arm, leg, {"num": t.get("num", band), "numStroke": t.get("numStroke"), "upper": body, "numY": 84, "numPx": 44}


STYLES = {"panels": style_panels, "fade": style_fade, "cloud": style_cloud, "stripe": style_stripe, "name": style_name, "bolt": style_bolt, "split": style_split, "raglan": style_raglan, "hoop": style_hoop}

# ---------------------------------------------------------------------------------------------
# the teams (colours match Config.Story.Kits where the team already had one)
# ---------------------------------------------------------------------------------------------
TEAMS = {
    # Garam Academy, Rui's school: reference 1 (the black-and-orange #12), navy with orange
    "Garam": {"style": "panels", "body": (26, 32, 64), "accent": (255, 124, 28), "trim": (255, 170, 80), "numbers": [4, 7, 2, 11]},
    # the Mokpo Herons: Dongha's own reference, red fading to sea green
    "Herons": {"style": "fade", "top": (170, 28, 34), "mid": (214, 92, 40), "bottom": (40, 190, 140), "trim": (30, 140, 110), "trim2": (170, 28, 34), "num": (24, 60, 52), "numStroke": (150, 240, 200), "streak": (120, 230, 190), "bias": 1.0, "numbers": [4, 10, 3, 1, 8]},
    # Byeorak High, YeJun's school: reference 5 (the black-and-gold #25), the name across in gold
    "Thunder": {"style": "name", "name": "BYEORAK", "body": (22, 22, 26), "accent": (240, 190, 50), "rib": (150, 150, 150), "numbers": [1, 5, 9, 3]},
    # the Incheon Storm, YeJun's pro team: their own, a lightning band across black
    "Storm": {"style": "bolt", "body": (20, 20, 26), "accent": (250, 212, 40), "numbers": [1, 6, 12, 3]},
    # the Seoul Skyhawks: reference 6 (the white-to-navy #3, zip collar), white into Valen's purple
    "Skyhawks": {"style": "fade", "collar": "zip", "top": (246, 246, 250), "mid": (156, 104, 214), "bottom": (66, 26, 122), "trim": (90, 60, 160), "num": (250, 248, 255), "numStroke": (60, 28, 124), "streak": (230, 220, 255), "bias": 0.7, "shorts": (52, 26, 104), "numbers": [7, 13, 3, 5]},
    # Haeyang Marine High, Kaien's school: reference 2 (the white-to-navy #10), red trim
    "Haeyang": {"style": "fade", "top": (248, 248, 250), "bottom": (24, 44, 92), "trim": (24, 44, 92), "trim2": (200, 40, 50), "shoulderStripe": (200, 40, 50), "num": (24, 44, 92), "streak": (120, 150, 200), "bias": 0.85, "numbers": [10, 6, 2, 8]},
    # Haeoreum High, Hwan's school: reference 3, a white shirt under a red cloud collar
    "Haeoreum": {"style": "cloud", "body": (246, 244, 238), "band": (200, 40, 40), "gold": (236, 190, 60), "num": (200, 40, 40), "numbers": [1, 6, 3, 9]},
    # Baekho Tech, Shu's school: reference 4 (the black-and-pink #15)
    "Baekho": {"style": "stripe", "body": (28, 28, 32), "accent": (236, 110, 180), "num": (245, 245, 245), "numbers": [15, 4, 2, 9]},
    # Cheonghae High, Seho's school: reference 7 (the white-and-blue #9), in teal
    "Cheonghae": {"style": "split", "dark": (20, 110, 140), "light": (245, 250, 250), "trim": (20, 80, 100), "numbers": [9, 5, 2, 11]},
    # the Daegu Ironworks: their own, riveted bands, rust and black
    "Ironworks": {"style": "hoop", "body": (32, 32, 34), "band": (170, 70, 40), "trim": (200, 110, 60), "num": (230, 230, 230), "numStroke": (170, 70, 40), "numbers": [31, 8, 2, 14]},
    # Cheongun Academy: the raglan cut, white with blue sleeves
    "Cheongun": {"style": "raglan", "body": (240, 242, 248), "sleeve": (36, 70, 190), "num": (36, 70, 190), "numbers": [1, 4, 7, 12]},
    # the Jeonju Foxes: the split cut in orange and white
    "Foxes": {"style": "split", "dark": (220, 100, 30), "light": (248, 246, 240), "trim": (160, 60, 20), "numbers": [11, 3, 6, 9]},
}


# ---------------------------------------------------------------------------------------------
# the polish (the owner, 2026-11-26: "they are a good base, but you can definetely polish them",
# "focus on the good ones": the marketplace's best kits have big outlined numbers, a brand mark and
# the team's name in its own script on the chest, folds and shading baked in, a hem and seams)
# ---------------------------------------------------------------------------------------------
import numpy as np

HANGUL = r"C:\Windows\Fonts\malgunbd.ttf"
# each team's name in Korean, small on the chest where the anime kits carry kanji
LOCAL = {"Garam": "가람", "Herons": "목포", "Thunder": "벼락", "Storm": "인천", "Skyhawks": "서울", "Haeyang": "해양",
         "Haeoreum": "해오름", "Baekho": "백호", "Cheonghae": "청해", "Ironworks": "대구", "Cheongun": "청운", "Foxes": "전주"}


def luma(c):
    return 0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2]


def shade(strip, faces, curve=0.2, top=0.06):
    """Round each face: darker toward its edges (the body turning away), a touch lighter high up."""
    a = np.asarray(strip.im).astype(np.float32)
    h, w = a.shape[0], a.shape[1]
    mult = np.ones((h, w), np.float32)
    for x0, fw in faces:
        x0s, x1s = int(x0 * S), int((x0 + fw) * S)
        xs = np.arange(x0s, x1s)
        t = (xs - (x0s + x1s) / 2) / ((x1s - x0s) / 2)
        mult[:, x0s:x1s] *= (1 - curve * t ** 2)[None, :]
    ys = np.arange(h) / h
    mult *= (1 + top * (1 - ys) ** 2 - 0.05 * ys ** 3)[:, None]
    a[..., :3] = np.clip(a[..., :3] * mult[..., None], 0, 255)
    strip.im = Image.fromarray(a.astype(np.uint8), "RGBA")
    strip.d = ImageDraw.Draw(strip.im)


def folds(strip, strokes, dark=46, light=26, blur=2.2):
    """Soft creases: a dark stroke with a light one beside it, blurred, only over the cloth."""
    lay = Image.new("RGBA", strip.im.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    for pts, wd in strokes:
        d.line([(x * S, y * S) for x, y in pts], fill=(0, 0, 0, dark), width=int(wd * S), joint="curve")
    hi = Image.new("RGBA", strip.im.size, (0, 0, 0, 0))
    hd = ImageDraw.Draw(hi)
    for pts, wd in strokes:
        hd.line([((x + 1.6) * S, (y - 1.2) * S) for x, y in pts], fill=(255, 255, 255, light), width=int(wd * 0.7 * S), joint="curve")
    lay = lay.filter(ImageFilter.GaussianBlur(blur * S))
    hi = hi.filter(ImageFilter.GaussianBlur(blur * S))
    alpha = strip.im.split()[3]
    for l in (lay, hi):
        la = Image.fromarray(np.minimum(np.asarray(l.split()[3]), np.asarray(alpha)))
        l.putalpha(la)
        strip.im.alpha_composite(l)
    strip.d = ImageDraw.Draw(strip.im)


def mesh(strip, alpha=16, step=3):
    """The sublimated mesh's dot texture, faint, only over the cloth."""
    lay = Image.new("RGBA", strip.im.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    r = 0.45 * S
    for yi, y in enumerate(np.arange(0, strip.h / S, step)):
        off = (step / 2) if yi % 2 else 0
        for x in np.arange(off, strip.w / S, step):
            d.ellipse([x * S - r, y * S - r, x * S + r, y * S + r], fill=(0, 0, 0, alpha))
    la = Image.fromarray(np.minimum(np.asarray(lay.split()[3]), np.asarray(strip.im.split()[3])))
    lay.putalpha(la)
    strip.im.alpha_composite(lay)
    strip.d = ImageDraw.Draw(strip.im)


def stitches(strip, pts, color, every=2.4, length=1.2, wd=0.6):
    (x0, y0), (x1, y1) = pts
    n = int(math.hypot(x1 - x0, y1 - y0) / every)
    for i in range(n):
        t0, t1 = i / n, (i + length / every) / n
        strip.line([(x0 + (x1 - x0) * t0, y0 + (y1 - y0) * t0), (x0 + (x1 - x0) * t1, y0 + (y1 - y0) * t1)], color, wd)


def brand(color):
    """Our own maker's mark: a little ball arc and RALLY."""
    f = font(7 * S, "Bold")
    txt = "RALLY"
    bb = f.getbbox(txt)
    w, h = bb[2] - bb[0] + 12 * S, max(bb[3] - bb[1], 8 * S) + 2 * S
    im = Image.new("RGBA", (int(w), int(h)), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.ellipse([0, h / 2 - 4 * S, 8 * S, h / 2 + 4 * S], outline=color, width=int(1.2 * S))
    d.arc([1.5 * S, h / 2 - 6 * S, 12 * S, h / 2 + 2 * S], 120, 230, fill=color, width=int(1.0 * S))
    d.text((11 * S - bb[0], (h - (bb[3] - bb[1])) / 2 - bb[1]), txt, font=f, fill=color)
    return im


def local_name(team, color):
    txt = LOCAL.get(team)
    if not txt:
        return None
    f = ImageFont.truetype(HANGUL, 9 * S)
    bb = f.getbbox(txt)
    im = Image.new("RGBA", (bb[2] - bb[0] + 4 * S, bb[3] - bb[1] + 4 * S), (0, 0, 0, 0))
    ImageDraw.Draw(im).text((2 * S - bb[0], 2 * S - bb[1]), txt, font=f, fill=color)
    return im


def big_number(n, px, fill, outline, shadow=True, style="Bold Condensed"):
    """A team number as the good kits do it: tall and heavy, a thick outline, a soft drop shadow."""
    core = text_img(str(n), px, rgba(fill), stroke=max(1, round(px / 20)), stroke_color=rgba(outline), style=style, track=-1 if px > 30 else 0)
    if not shadow:
        return core
    pad = 4 * S
    im = Image.new("RGBA", (core.width + pad * 2, core.height + pad * 2), (0, 0, 0, 0))
    sh = Image.new("RGBA", core.size, (0, 0, 0, 0))
    sh.putalpha(core.split()[3].point(lambda v: v * 0.45))
    sh = sh.filter(ImageFilter.GaussianBlur(1.2 * S))
    im.alpha_composite(sh, (pad + int(1.5 * S), pad + int(2 * S)))
    im.alpha_composite(core, (pad, pad))
    return im


TORSO_FACES = [(0, 64), (64, 128), (192, 64), (256, 128)]
ARM_FACES = [(0, 64), (64, 64), (128, 64), (192, 64)]


def finish_torso(tor, spec, info):
    mesh(tor)
    # creases: from each armpit toward the middle, under the chest, at the waist, on the back too
    st = []
    for fx in (64, 256):
        st += [([(fx + 4, 34), (fx + 22, 50), (fx + 34, 70)], 3), ([(fx + 124, 34), (fx + 106, 50), (fx + 94, 70)], 3),
               ([(fx + 14, 104), (fx + 40, 100), (fx + 58, 106)], 2.4), ([(fx + 74, 108), (fx + 98, 101), (fx + 116, 105)], 2.4),
               ([(fx + 30, 84), (fx + 44, 92)], 2), ([(fx + 98, 84), (fx + 84, 93)], 2)]
    for sx in (32, 224):
        st += [([(sx - 8, 40), (sx, 60), (sx + 4, 90)], 3)]
    folds(tor, st)
    shade(tor, TORSO_FACES, 0.24)
    # a hem round the bottom, stitched; seams down the sides
    hem = Image.new("RGBA", tor.im.size, (0, 0, 0, 0))
    ImageDraw.Draw(hem).rectangle([0, 121 * S, tor.w, 128 * S], fill=(0, 0, 0, 60))
    hem.putalpha(Image.fromarray(np.minimum(np.asarray(hem.split()[3]), np.asarray(tor.im.split()[3]))))
    tor.im.alpha_composite(hem)
    tor.d = ImageDraw.Draw(tor.im)
    seam = (255, 255, 255, 70) if luma(info["upper"]) < 110 else (0, 0, 0, 60)
    stitches(tor, [(0, 120), (384, 120)], seam)
    for sx in (32, 224):
        stitches(tor, [(sx, 4), (sx, 120)], seam)
    # chest marks: our maker's mark on the wearer's right, the team's Korean name on the left
    def under(x0, x1, y0, y1):  # the cloth's colour where a mark goes, to pick light or dark ink
        reg = np.asarray(tor.im.crop((int(x0 * S), int(y0 * S), int(x1 * S), int(y1 * S))).convert("RGB")).reshape(-1, 3).mean(0)
        return (240, 240, 240) if luma(reg) < 135 else (36, 36, 44)

    b = brand(rgba(info.get("mark") or under(64 + 14, 64 + 42, 28, 38), 235))
    tor.im.alpha_composite(b, (int((64 + 14) * S), int(28 * S)))
    ln = local_name(spec["team"], rgba(info.get("local") or under(64 + 90, 64 + 112, 26, 38), 235))
    if ln and spec["style"] != "name":
        tor.im.alpha_composite(ln, (int((64 + 112) * S - ln.width), int(26 * S)))


def finish_arm(arm):
    mesh(arm)
    folds(arm, [([(66, 8), (80, 22), (96, 30)], 3), ([(70, 40), (100, 44)], 2)])  # under the arm, on its inner face
    shade(arm, ARM_FACES, 0.28)
    stitches(arm, [(0, SLEEVE - 1.5), (256, SLEEVE - 1.5)], (255, 255, 255, 60))


def finish_leg(leg):
    mesh(leg)
    folds(leg, [([(10, 40), (30, 34), (50, 40)], 2.4), ([(140, 30), (160, 38)], 2.4), ([(74, 10), (90, 30)], 2.2)])
    shade(leg, ARM_FACES, 0.26)
    stitches(leg, [(0, SHORTS - 2), (256, SHORTS - 2)], (255, 255, 255, 60))


def build(team, spec, number=None):
    spec = dict(spec, team=team)
    tor, arm, leg, info = STYLES[spec["style"]](spec)
    # numbers: big and outlined on the front and back, small on the shorts
    num_small = None
    if number is not None:
        npx = info.get("numPx", 64)
        ny = info.get("numY", 76)
        fill = info["num"]
        outline = info.get("numStroke")
        if outline is None:
            outline = lerp(info["upper"], (0, 0, 0), 0.6) if luma(fill) > luma(info["upper"]) else (245, 245, 245)
        place_center(tor, big_number(number, npx, fill, outline), 64 + 64, ny)
        place_center(tor, big_number(number, npx + 16, fill, outline), 256 + 64, 66)
        if info.get("underline"):
            tor.rect(64 + 54, ny + npx * 0.46, 64 + 74, ny + npx * 0.46 + 3, rgba(info["underline"]))
        num_small = big_number(number, 16, fill, outline, shadow=False)
    finish_torso(tor, spec, info)
    finish_arm(arm)
    if info.get("rightArm"):
        finish_arm(info["rightArm"])
    finish_leg(leg)
    shirt = Image.new("RGBA", (W * S, H * S), (0, 0, 0, 0))
    pants = Image.new("RGBA", (W * S, H * S), (0, 0, 0, 0))

    def put(dst, strip, sx, rect):
        x, y, w, h = rect
        dst.alpha_composite(strip.im.crop((sx * S, 0, (sx + w) * S, h * S)), (x * S, y * S))

    for face, sx in TORSO_ORDER:
        put(shirt, tor, sx, TORSO[face])
    up = Image.new("RGBA", (128 * S, 64 * S), rgba(info["upper"]))
    shirt.alpha_composite(up, (TORSO_UP[0] * S, TORSO_UP[1] * S))
    down = Image.new("RGBA", (128 * S, 64 * S), rgba(lerp(info["upper"], (0, 0, 0), 0.3)))
    shirt.alpha_composite(down, (TORSO_DOWN[0] * S, TORSO_DOWN[1] * S))
    for arm_faces, upxy in ((RARM, RARM_UP), (LARM, LARM_UP)):
        a = info.get("rightArm", arm) if arm_faces is RARM else arm
        for face, sx in ARM_ORDER:
            put(shirt, a, sx, arm_faces[face] + (64, 128))
        cap = Image.new("RGBA", (64 * S, 64 * S), rgba(info["upper"]))
        shirt.alpha_composite(cap, (upxy[0] * S, upxy[1] * S))
    # pants: the torso part all shorts, the legs short
    base = leg.im.crop((0, 0, 1 * S, 1 * S)).resize((1, 1)).getpixel((0, 0))
    waist = Image.new("RGBA", (384 * S, 128 * S), base)
    wd = Strip(384)
    wd.im = waist
    wd.d = ImageDraw.Draw(waist)
    # the waistband, and a drawstring at the front
    wd.rect(0, 96, 384, 110, rgba(lerp(base[:3], (0, 0, 0), 0.25)))
    stitches(wd, [(0, 97.5), (384, 97.5)], (255, 255, 255, 70))
    stitches(wd, [(0, 108.5), (384, 108.5)], (255, 255, 255, 70))
    wd.line([(64 + 58, 103), (64 + 54, 118)], (240, 240, 240, 255), 1.6)
    wd.line([(64 + 70, 103), (64 + 75, 117)], (240, 240, 240, 255), 1.6)
    shade(wd, TORSO_FACES, 0.2)
    for face, sx in TORSO_ORDER:
        put(pants, wd, sx, TORSO[face])
    pants.alpha_composite(Image.new("RGBA", (128 * S, 64 * S), base), (TORSO_UP[0] * S, TORSO_UP[1] * S))
    pants.alpha_composite(Image.new("RGBA", (128 * S, 64 * S), base), (TORSO_DOWN[0] * S, TORSO_DOWN[1] * S))
    m = Image.new("L", leg.im.size, 0)
    ImageDraw.Draw(m).rectangle([0, 0, leg.w, SHORTS * S], fill=255)
    leg.im.putalpha(Image.composite(leg.im.split()[3], m, m))
    lleg = Strip(256)
    lleg.im = leg.im.copy()
    if num_small is not None:
        place_center(lleg, num_small, 36, SHORTS - 13)
    for arm_faces, upxy in ((RARM, RARM_UP), (LARM, LARM_UP)):
        for face, sx in ARM_ORDER:
            put(pants, lleg if arm_faces is LARM else leg, sx, arm_faces[face] + (64, 128))
        pants.alpha_composite(Image.new("RGBA", (64 * S, 64 * S), base), (upxy[0] * S, upxy[1] * S))
    return shirt.resize((W, H), Image.LANCZOS), pants.resize((W, H), Image.LANCZOS)


ROLES = ("WS", "MB", "SE")


def main(names):
    os.makedirs(OUT, exist_ok=True)
    for team in names or TEAMS:
        spec = TEAMS[team]
        # one kit per role: a story team has one wing spiker, one middle and one setter, and
        # its numbers list goes in that order
        for role, n in zip(ROLES, spec["numbers"]):
            shirt, pants = build(team, spec, n)
            shirt.save(os.path.join(OUT, "%s_%s.png" % (team, role)))
            pants.save(os.path.join(OUT, "%s_%s_pants.png" % (team, role)))
        print(team, "ok")


if __name__ == "__main__":
    main(sys.argv[1:])
