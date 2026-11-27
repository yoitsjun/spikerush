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
    """Reference 3, Haeoreum (sunrise): a warm white shirt under a red collar band scrolled in
    gold, a sun rising from the hem with red rays fanning up behind the number, tone-on-tone
    clouds in the cloth, red and gold piping and cuffs; red shorts with gold clouds and a stripe.
    (the owner, 2026-11-26, of its first pass: "work on this one a bit")"""
    body, band, gold = t["body"], t["band"], t["gold"]
    tor = Strip(384)
    tor.paste(vgrad(tor.w, tor.h, body, lerp(body, (230, 200, 170), 0.35)))
    # tone-on-tone cloud scrolls in the cloth
    tone = Image.new("RGBA", (tor.w, tor.h), (0, 0, 0, 0))
    td = ImageDraw.Draw(tone)
    ink = rgba(lerp(body, (200, 150, 110), 0.55), 255)
    for row, y in enumerate(range(34, 128, 18)):
        for x in range(-10 + (row % 2) * 16, 400, 32):
            for dx, r in ((-5, 3.5), (0, 5), (5, 3.5)):
                td.arc([(x + dx - r) * S, (y - r) * S, (x + dx + r) * S, (y + r) * S], 180, 360, fill=ink, width=int(0.9 * S))
            td.line([(x - 9) * S, y * S, (x + 9) * S, y * S], fill=ink, width=int(0.9 * S))
    tor.paste(tone)
    # dawn at the hem: a warm gold glow rising, a gold sun (an outline, never a red disc, and no
    # rays: a red sun with rays on white is the Rising Sun flag, an insult in Korea; the owner
    # caught it, 2026-11-26), half behind cloud scrolls
    glow = vgrad(tor.w, tor.h, body, lerp(gold, (255, 170, 90), 0.4), lerp(body, gold, 0.18), 2.2)
    gm = Image.new("L", (tor.w, tor.h), 0)
    ImageDraw.Draw(gm).rectangle([0, int(64 * S), tor.w, tor.h], fill=255)
    gm = gm.filter(ImageFilter.GaussianBlur(14 * S))
    tor.im.paste(Image.composite(glow, tor.im, gm), (0, 0))
    tor.d = ImageDraw.Draw(tor.im)
    sun = Image.new("RGBA", (tor.w, tor.h), (0, 0, 0, 0))
    sd = ImageDraw.Draw(sun)
    for cx in (64 + 64, 256 + 64):
        sd.ellipse([(cx - 20) * S, (120 - 20) * S, (cx + 20) * S, (120 + 20) * S], fill=rgba(lerp(gold, (255, 240, 200), 0.55)))
        sd.ellipse([(cx - 20) * S, (120 - 20) * S, (cx + 20) * S, (120 + 20) * S], outline=rgba(gold), width=int(1.6 * S))
        # cloud scrolls drifting over its lower half
        for ox, oy, sc in ((-26, 118, 1.0), (16, 124, 1.15), (-4, 128, 0.9)):
            x0, y0 = cx + ox, oy
            for dx, r in ((-9, 6), (0, 8), (9, 6)):
                sd.pieslice([(x0 + dx * sc - r * sc) * S, (y0 - r * sc) * S, (x0 + dx * sc + r * sc) * S, (y0 + r * sc) * S], 180, 360, fill=rgba(body))
                sd.arc([(x0 + dx * sc - r * sc) * S, (y0 - r * sc) * S, (x0 + dx * sc + r * sc) * S, (y0 + r * sc) * S], 180, 360, fill=rgba(gold), width=int(1.3 * S))
            sd.rectangle([(x0 - 18 * sc) * S, y0 * S, (x0 + 18 * sc) * S, (y0 + 8) * S], fill=rgba(body))
            sd.line([(x0 - 18 * sc) * S, y0 * S, (x0 + 18 * sc) * S, y0 * S], fill=rgba(gold), width=int(1.3 * S))
    tor.paste(sun)
    # piping down the sides: red, a gold thread in it
    for sx in (32, 224):
        tor.rect(sx - 3, 30, sx + 3, 128, rgba(band))
        tor.rect(sx - 0.6, 30, sx + 0.6, 128, rgba(gold))
    # the collar band, scalloped, its scallops edged in gold
    yoke = Image.new("RGBA", (tor.w, tor.h), (0, 0, 0, 0))
    yd = ImageDraw.Draw(yoke)
    yd.rectangle([0, 0, tor.w, 20 * S], fill=rgba(band))
    for i in range(24):
        cx = i * 16 + 8
        yd.ellipse([(cx - 8) * S, 12 * S, (cx + 8) * S, 28 * S], fill=rgba(band))
    tor.paste(yoke)
    for i in range(24):
        cx = i * 16 + 8
        tor.d.arc([(cx - 8) * S, 12 * S, (cx + 8) * S, 28 * S], 0, 180, fill=rgba(gold), width=int(1.4 * S))
        # a little cloud scroll in each scallop
        tor.d.arc([(cx - 4) * S, 10 * S, (cx + 1) * S, 15 * S], 180, 360, fill=rgba(gold), width=int(1.0 * S))
        tor.d.arc([(cx - 1) * S, 9 * S, (cx + 5) * S, 15 * S], 180, 360, fill=rgba(gold), width=int(1.0 * S))
        tor.line([(cx - 5, 15.5), (cx + 6, 15.5)], rgba(gold), 0.9)
    # a pointed shirt collar at the front
    tor.poly([(64 + 46, 0), (64 + 64, 14), (64 + 82, 0), (64 + 76, 0), (64 + 64, 8), (64 + 52, 0)], rgba(body))
    tor.line([(64 + 44, 0), (64 + 64, 16), (64 + 84, 0)], rgba(gold), 1.6)
    arm = Strip(256)
    arm.paste(vgrad(arm.w, arm.h, body, lerp(body, (230, 200, 170), 0.3)))
    arm.rect(0, 0, 256, 14, rgba(band))
    arm.rect(0, 14, 256, 15.5, rgba(gold))
    arm.rect(0, SLEEVE - 4, 256, SLEEVE + 4, rgba(band))  # the cuff
    arm.rect(0, SLEEVE - 5.5, 256, SLEEVE - 4, rgba(gold))
    for x in range(8, 256, 32):  # a scroll on each face of the cuff
        arm.d.arc([(x - 4) * S, (SLEEVE - 1) * S, (x + 4) * S, (SLEEVE + 5) * S], 180, 360, fill=rgba(gold), width=int(0.9 * S))
    sleeve_mask(arm, SLEEVE + 4)
    leg = Strip(256)
    leg.paste(vgrad(leg.w, leg.h, band, lerp(band, (0, 0, 0), 0.25)))
    for cx in (100, 170):  # a cloud scroll near the hem, inside and back (the front has the number)
        y = SHORTS - 16
        for dx, r in ((-12, 7), (0, 10), (12, 7)):
            leg.d.arc([(cx + dx - r) * S, (y - r) * S, (cx + dx + r) * S, (y + r) * S], 180, 360, fill=rgba(gold), width=int(1.8 * S))
        leg.line([(cx - 22, y), (cx + 22, y)], rgba(gold), 1.8)
        leg.d.arc([(cx + 14) * S, (y - 2) * S, (cx + 26) * S, (y + 10) * S], 270, 90, fill=rgba(gold), width=int(1.8 * S))
    leg.rect(218, 0, 224, SHORTS, rgba(gold))  # a gold stripe down the outer side
    leg.rect(0, SHORTS - 4, 256, SHORTS - 2.5, rgba(gold))
    return tor, arm, leg, {"num": band, "numStroke": gold, "upper": band, "numY": 72, "numPx": 66}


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
    """The Storm's own (the owner, 2026-11-26: "go back to the original vanta jersey, just enhance
    that one"): black under flat curling storm clouds and slanting rain, a jagged lightning band
    across the chest and back, yellow into orange with a hard black edge, a white-hot highlight
    and a wide glow; glowing lightning forks off it (TEAM_MOTIF's storm)."""
    body, acc = t["body"], t["accent"]
    hot = t.get("hot", (255, 150, 30))
    tor = Strip(384)
    tor.paste(vgrad(tor.w, tor.h, lerp(body, (40, 46, 70), 0.5), lerp(body, (0, 0, 0), 0.35)))
    # storm clouds: flat curled shapes in charcoal over the shoulders (a print's clouds, not a photo's)
    cl = Image.new("RGBA", (tor.w, tor.h), (0, 0, 0, 0))
    cd = ImageDraw.Draw(cl)
    cloud = (44, 48, 66, 255)
    edge = (70, 76, 102, 255)
    for cx, cy, sc in ((10, 12, 1.1), (60, 6, 1.3), (118, 14, 1.0), (176, 8, 1.2), (232, 12, 1.1), (288, 6, 1.3), (344, 14, 1.0), (394, 10, 1.1)):
        for dx, dy, r in ((-14, 4, 9), (-2, -2, 12), (12, 3, 9), (24, 6, 6)):
            x, y, rr = cx + dx * sc, cy + dy * sc, r * sc
            cd.ellipse([(x - rr) * S, (y - rr) * S, (x + rr) * S, (y + rr) * S], fill=cloud)
        for dx, dy, r in ((-14, 4, 9), (-2, -2, 12), (12, 3, 9)):
            x, y, rr = cx + dx * sc, cy + dy * sc, r * sc
            cd.arc([(x - rr) * S, (y - rr) * S, (x + rr) * S, (y + rr) * S], 200, 340, fill=edge, width=int(1.2 * S))
            cd.arc([(x - rr * 0.5) * S, (y - rr * 0.5) * S, (x + rr * 0.5) * S, (y + rr * 0.5) * S], 180, 330, fill=edge, width=int(0.9 * S))
    tor.paste(cl)
    # slanting rain, faint
    rain = Image.new("RGBA", (tor.w, tor.h), (0, 0, 0, 0))
    rd = ImageDraw.Draw(rain)
    import random
    rnd = random.Random(5)
    for _ in range(140):
        x, y = rnd.uniform(0, 384), rnd.uniform(20, 128)
        ln = rnd.uniform(5, 11)
        rd.line([(x * S, y * S), ((x - ln * 0.3) * S, (y + ln) * S)], fill=(150, 165, 210, 60), width=int(0.6 * S))
    tor.paste(rain)
    bolt = [(0, 30), (70, 22), (96, 40), (150, 24), (176, 48), (230, 30), (262, 46), (320, 28), (350, 44), (384, 34)]
    lower = [(x, y + 13) for x, y in reversed(bolt)]
    poly = [(x * S, y * S) for x, y in bolt + lower]
    # the glow: wide and bright under the band
    halo = Image.new("RGBA", (tor.w, tor.h), (0, 0, 0, 0))
    ImageDraw.Draw(halo).polygon(poly, fill=rgba(acc, 230))
    tor.paste(halo.filter(ImageFilter.GaussianBlur(7 * S)))
    tor.paste(halo.filter(ImageFilter.GaussianBlur(2.5 * S)))
    # the band: yellow into orange, a black edge, a white-hot line along its top
    fill = vgrad(tor.w, tor.h, acc, hot)
    fm = Image.new("L", (tor.w, tor.h), 0)
    ImageDraw.Draw(fm).polygon(poly, fill=255)
    tor.im.paste(fill, (0, 0), fm)
    tor.d = ImageDraw.Draw(tor.im)
    tor.line(bolt, (10, 10, 14, 255), 1.4)
    tor.line([(x, y + 13) for x, y in bolt], (10, 10, 14, 255), 1.4)
    tor.line([(x, y + 2.2) for x, y in bolt], (255, 252, 230, 255), 1.1)
    tor.poly([(x, y + 13.7) for x, y in bolt] + [(x, y + 17) for x, y in reversed(bolt)], rgba(lerp(hot, (0, 0, 0), 0.45)))
    tor.line([(64 + 44, -2), (64 + 64, 18), (64 + 84, -2)], rgba(acc), 4)
    tor.line([(64 + 44, 1.5), (64 + 64, 21.5), (64 + 84, 1.5)], (10, 10, 14, 255), 1.0)
    tor.line([(256 + 46, -2), (256 + 64, 8), (256 + 82, -2)], rgba(acc), 4)
    arm = Strip(256)
    arm.paste(vgrad(arm.w, arm.h, lerp(body, (40, 46, 70), 0.4), lerp(body, (0, 0, 0), 0.15)))
    sb = [(0, 6), (60, 2), (80, 12), (140, 4), (170, 14), (256, 6), (256, 14), (170, 22), (140, 12), (80, 20), (60, 10), (0, 14)]
    ah = Image.new("RGBA", (arm.w, arm.h), (0, 0, 0, 0))
    ImageDraw.Draw(ah).polygon([(x * S, y * S) for x, y in sb], fill=rgba(acc, 220))
    arm.paste(ah.filter(ImageFilter.GaussianBlur(3 * S)))
    arm.poly(sb, rgba(acc))
    arm.rect(0, SLEEVE - 4, 256, SLEEVE, rgba(acc))
    arm.rect(0, SLEEVE - 5, 256, SLEEVE - 4, (10, 10, 14, 255))
    sleeve_mask(arm, SLEEVE)
    leg = Strip(256)
    leg.paste(vgrad(leg.w, leg.h, body, lerp(body, (0, 0, 0), 0.2)))
    lb = [(222, 0), (238, 0), (229, 24), (242, 24), (218, SHORTS), (226, 30), (212, 30)]
    lh = Image.new("RGBA", (leg.w, leg.h), (0, 0, 0, 0))
    ImageDraw.Draw(lh).polygon([(x * S, y * S) for x, y in lb], fill=rgba(acc, 220))
    leg.paste(lh.filter(ImageFilter.GaussianBlur(2.5 * S)))
    leg.poly(lb, rgba(acc))
    leg.rect(0, SHORTS - 4, 256, SHORTS - 2.5, rgba(acc))
    return tor, arm, leg, {"num": (255, 255, 255), "numStroke": acc, "upper": body, "numY": 80, "numPx": 70}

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


def _great_wave(d, x0, base, w, h, fill, ink, flip=False):
    """A woodblock wave: a smooth swell rising to a crest that curls forward into a hook (a
    crescent with foam claws on its lip), ink lines following the swell. Strip units, scaled by S."""
    def X(u):
        return (x0 + (w - u) if flip else x0 + u)

    top = base - h
    cu = w * 0.30  # the crest's position along the wave

    def prof(u):  # the swell's top edge: steep before the crest, a long slope after
        if u < cu:
            t = u / cu
            return base - h * 0.62 * (t ** 1.6)
        t = (u - cu) / (w - cu)
        return base - h * 0.62 * (1 - t) ** 1.3 - h * 0.08 * t

    us = [w * k / 60 for k in range(61)]
    body = [(X(0) * S, base * S)] + [(X(u) * S, prof(u) * S) for u in us] + [(X(w) * S, base * S)]
    # the curl: a crescent hooking forward over the crest (the hook, its hollow, the swell over both)
    r = h * 0.30
    cx, cy = cu + r * 0.15, base - h * 0.62 - r * 0.55
    def disk(x, y, rr, c):
        d.ellipse([(X(x) - rr) * S, (y - rr) * S, (X(x) + rr) * S, (y + rr) * S], fill=c)
    disk(cx, cy, r, fill)
    disk(cx + r * 0.36, cy + r * 0.28, r * 0.52, ink)
    d.polygon([(X(cx + r * 0.36) * S, (cy + r * 0.28) * S), (X(cx + r * 1.15) * S, (cy + r * 0.05) * S), (X(cx + r * 1.15) * S, (cy + r * 0.9) * S), (X(cx + r * 0.5) * S, (cy + r * 0.9) * S)], fill=ink)
    d.polygon([(X(cu - r * 0.9) * S, prof(cu - r * 0.9) * S), (X(cx - r * 0.95) * S, cy * S), (X(cx - r * 0.2) * S, (cy + r * 0.9) * S), (X(cu + r * 0.2) * S, prof(cu + r * 0.2) * S)], fill=fill)
    d.polygon(body, fill=fill)
    # foam claws along the lip: little hooked fingers
    for k in range(7):
        a = math.radians(-70 + k * 15)
        ex, ey = cx + math.cos(a) * r, cy + math.sin(a) * r
        tx, ty = cx + math.cos(a) * (r + 4.5), cy + math.sin(a) * (r + 4.5)
        d.line([(X(ex) * S, ey * S), (X(tx) * S, ty * S)], fill=fill, width=max(1, int(2.4 * S)))
        disk(tx, ty, 1.5, fill)
    # ink lines following the swell
    for k in range(1, 6):
        off = k * h * 0.09
        pts = [(X(u) * S, min(base - 0.5, prof(u) + off + h * 0.04) * S) for u in us if u > cu * 0.55]
        d.line(pts, fill=ink, width=max(1, int((1.3 - k * 0.1) * S)), joint="curve")
    # a few spray dots off the crest
    for j, (u, v) in enumerate(((-0.4, -1.5), (0.3, -1.8), (1.1, -1.4), (1.6, -0.7))):
        rr = 1.5 - (j % 2) * 0.5
        disk(cx + u * r, cy + v * r, rr, fill)

GREAT_WAVE = os.path.join(HERE, "art", "great_wave.png")  # Hokusai's Great Wave (1831, public domain): its foam in white


def wave_art(box, height, flip=False, tint=(255, 255, 255), fade=None):
    """A piece of the Great Wave (box in the 1800-wide cut's pixels), `height` strip units tall;
    `fade` ("left"/"right") softens the side where the print is cut off."""
    art = Image.open(GREAT_WAVE).convert("RGBA")
    k = art.width / 1800
    piece = art.crop(tuple(int(v * k) for v in box))
    if flip:
        piece = piece.transpose(Image.FLIP_LEFT_RIGHT)
    h = int(height * S)
    piece = piece.resize((int(piece.width * h / piece.height), h), Image.LANCZOS)
    tinted = Image.new("RGBA", piece.size, tint + (255,))
    a = np.asarray(piece.split()[3]).astype(np.float32)
    if fade:
        n = max(1, int(piece.width * 0.22))
        ramp = np.linspace(0, 1, n) ** 1.5
        if fade == "left":
            a[:, :n] *= ramp[None, :]
        else:
            a[:, -n:] *= ramp[::-1][None, :]
    tinted.putalpha(Image.fromarray(a.astype(np.uint8)))
    return tinted


def style_mariners(t):
    """The Busan Mariners (the owner, 2026-11-26: "we can take inspo from this wave one", the
    marketplace's black #17, then "this wave also is pretty ugly" of the one drawn here): black,
    Hokusai's Great Wave in white breaking across the lower body front and back, a thin swoosh
    across the chest, the number high on the chest."""
    body, wave, acc = t["body"], t["wave"], t["accent"]
    tor = Strip(384)
    tor.paste(vgrad(tor.w, tor.h, lerp(body, (255, 255, 255), 0.06), lerp(body, (0, 0, 0), 0.3)))
    front = wave_art((0, 90, 1120, 900), 92, tint=wave, fade="left")
    tor.im.alpha_composite(front, (int(30 * S), int(tor.h - front.height)))
    back = wave_art((0, 90, 1120, 900), 88, flip=True, tint=wave, fade="right")
    tor.im.alpha_composite(back, (int(256 + 128 - 4) * S - back.width, int(tor.h - back.height)))
    tor.d = ImageDraw.Draw(tor.im)
    # a thin swoosh across the chest, in the accent
    pts = [(0, 40), (64, 36), (64 + 40, 44), (64 + 96, 30), (192, 24), (256, 30), (256 + 64, 40), (384, 34)]
    tor.line(pts, rgba(acc), 1.6)
    tor.line([(64 + 44, -2), (64 + 64, 14), (64 + 84, -2)], rgba(acc), 3)
    arm = Strip(256)
    arm.paste(vgrad(arm.w, arm.h, body, lerp(body, (0, 0, 0), 0.15)))
    arm.rect(0, 30, 256, 34, rgba(wave))
    arm.rect(0, 36, 256, 37.5, rgba(acc))
    arm.rect(0, SLEEVE - 3, 256, SLEEVE, rgba(acc))
    sleeve_mask(arm, SLEEVE)
    leg = Strip(256)
    leg.paste(vgrad(leg.w, leg.h, body, lerp(body, (0, 0, 0), 0.2)))
    swell = wave_art((1100, 760, 1800, 1200), SHORTS * 0.75, tint=wave, fade="left")
    leg.im.alpha_composite(swell, (int(150 * S), int(SHORTS * S - swell.height)))
    leg.d = ImageDraw.Draw(leg.im)
    return tor, arm, leg, {"num": wave, "numStroke": acc, "upper": body, "numY": 40, "numPx": 26, "numX": 64 + 98, "mark": None}


ART = os.path.join(HERE, "art")


def tone_map(im, stops):
    """Recolour a photo by brightness through colour stops [(luma, (r, g, b)), ...]."""
    g = np.asarray(im.convert("L")).astype(np.float32)
    xs = np.array([s[0] for s in stops], np.float32)
    out = np.zeros(g.shape + (4,), np.uint8)
    for c in range(3):
        out[..., c] = np.interp(g, xs, np.array([s[1][c] for s in stops], np.float32)).astype(np.uint8)
    out[..., 3] = 255
    return Image.fromarray(out, "RGBA")


def photo_panel(path, height, stops, flip=False):
    im = Image.open(path).convert("RGB")
    if flip:
        im = im.transpose(Image.FLIP_LEFT_RIGHT)
    h = int(height * S)
    im = im.resize((int(im.width * h / im.height), h), Image.LANCZOS)
    return tone_map(im, stops)


STORM_TONES = [(0, (8, 8, 14)), (60, (22, 26, 44)), (120, (52, 60, 96)), (175, (150, 130, 70)), (205, (255, 210, 50)), (240, (255, 248, 200)), (255, (255, 255, 255))]


def style_storm_photo(t):
    """The Incheon Storm (the owner, 2026-11-26: "leave the cool designs to the big teams", the art
    has to fit the team and its colours): a real lightning storm (NOAA's photograph, public domain)
    toned black, storm blue and electric yellow, its bolts striking down the front and the back."""
    body, acc = t["body"], t["accent"]
    tor = Strip(384)
    tor.paste(vgrad(tor.w, tor.h, body, body))
    # the front: the big bolt on the chest, the photo mirrored out to the right side
    a = photo_panel(os.path.join(ART, "lightning_noaa.jpg"), 128, STORM_TONES)
    am = a.transpose(Image.FLIP_LEFT_RIGHT)
    bolt_x = 0.22 * a.width  # (the big bolt's place in the photo)
    x0 = int(128 * S - bolt_x)
    front = Image.new("RGBA", (tor.w, tor.h), (0, 0, 0, 0))
    front.alpha_composite(a, (x0, 0))
    front.alpha_composite(am, (x0 - am.width, 0))
    # the back: the same storm mirrored, its big bolt off to the side of the number
    b = photo_panel(os.path.join(ART, "lightning_noaa.jpg"), 128, STORM_TONES, flip=True)
    bm = b.transpose(Image.FLIP_LEFT_RIGHT)
    bolt_b = 0.78 * b.width - 34 * S
    x1 = int(320 * S - bolt_b)
    back = Image.new("RGBA", (tor.w + 64 * S, tor.h), (0, 0, 0, 0))
    back.alpha_composite(b, (x1, 0))
    back.alpha_composite(bm, (x1 + b.width, 0))
    back.alpha_composite(bm, (x1 - bm.width, 0))
    # front from the right side's middle to the left side's middle; the back the rest (and its wrap)
    m = Image.new("L", (tor.w, tor.h), 0)
    ImageDraw.Draw(m).rectangle([0, 0, 224 * S, tor.h], fill=255)
    m = m.filter(ImageFilter.GaussianBlur(4 * S))
    tor.im.alpha_composite(back.crop((0, 0, tor.w, tor.h)))
    wrap = back.crop((tor.w, 0, tor.w + 64 * S, tor.h))
    mw = Image.new("L", (64 * S, tor.h), 0)
    ImageDraw.Draw(mw).rectangle([0, 0, 32 * S, tor.h], fill=255)
    mw = mw.filter(ImageFilter.GaussianBlur(4 * S))
    tor.im.paste(Image.composite(front, tor.im, m), (0, 0))
    tor.im.paste(Image.composite(wrap, tor.im.crop((0, 0, 64 * S, tor.h)), mw), (0, 0))
    tor.d = ImageDraw.Draw(tor.im)
    tor.line([(64 + 44, -2), (64 + 64, 16), (64 + 84, -2)], rgba(acc), 4)
    tor.line([(256 + 46, -2), (256 + 64, 8), (256 + 82, -2)], rgba(acc), 4)
    arm = Strip(256)
    arm.paste(vgrad(arm.w, arm.h, (22, 26, 44), body))
    arm.rect(0, SLEEVE - 4, 256, SLEEVE, rgba(acc))
    arm.rect(0, SLEEVE - 6.5, 256, SLEEVE - 5.5, rgba(acc))
    sleeve_mask(arm, SLEEVE)
    leg = Strip(256)
    leg.paste(vgrad(leg.w, leg.h, body, lerp(body, (0, 0, 0), 0.2)))
    leg.poly([(222, 0), (236, 0), (228, 24), (240, 24), (220, SHORTS), (226, 32), (214, 32)], rgba(acc))
    return tor, arm, leg, {"num": (255, 255, 255), "numStroke": (10, 10, 16), "upper": body, "numY": 80, "numPx": 70}


def ink_art(path, box, height, color, paper=222, span=130, flip=False, body=0.32, detail=3.2, fade_bottom=0.18):
    """An engraving as `color` lines: its strokes (local contrast) strong, its dark masses faint,
    so the feathers and reeds read instead of a flat silhouette; faded out at the bottom.
    Audubon's plates and the like. box in the file's pixels, `height` strip units tall."""
    im = Image.open(path).convert("RGB").crop(box)
    if flip:
        im = im.transpose(Image.FLIP_LEFT_RIGHT)
    h = int(height * S)
    im = im.resize((int(im.width * h / im.height), h), Image.LANCZOS)
    gi = im.convert("L")
    g = np.asarray(gi).astype(np.float32)
    blur = np.asarray(gi.filter(ImageFilter.GaussianBlur(3 * S))).astype(np.float32)
    dark = np.clip((paper - g) / span, 0, 1)
    lines = np.clip((blur - g) / 40.0, 0, 1)  # (strokes darker than their surroundings)
    a = np.clip(body * dark + detail * lines * dark ** 0.3, 0, 1)
    if fade_bottom:
        n = int(a.shape[0] * fade_bottom)
        a[-n:, :] *= np.linspace(1, 0, n)[:, None] ** 1.2
    out = Image.new("RGBA", im.size, color + (255,))
    out.putalpha(Image.fromarray((a * 255).astype(np.uint8)))
    return out

def art_piece(name, height, tint, flip=False, boost=1.0):
    """A prepared white-on-clear print (tools/jerseys/art), `height` strip units tall, tinted."""
    art = Image.open(os.path.join(ART, name)).convert("RGBA")
    if flip:
        art = art.transpose(Image.FLIP_LEFT_RIGHT)
    h = int(height * S)
    art = art.resize((int(art.width * h / art.height), h), Image.LANCZOS)
    out = Image.new("RGBA", art.size, tint + (255,))
    a = np.clip(np.asarray(art.split()[3]).astype(np.float32) * boost, 0, 255)
    n = max(1, int(a.shape[1] * 0.12))  # (soft sides: no straight edge where the print stops)
    ramp = np.linspace(0, 1, n) ** 1.4
    a[:, :n] *= ramp[None, :]
    a[:, -n:] *= ramp[::-1][None, :]
    out.putalpha(Image.fromarray(a.astype(np.uint8)))
    return out


def style_heron(t):
    """The Mokpo Herons (the owner, 2026-11-26: "leave the cool designs to the big teams", "shy away
    from the real life images"): Ohara Koson's egrets descending in snow (a woodblock, c. 1925,
    Rijksmuseum, CC0) in cream on deep harbour teal, a red trim for Dongha."""
    top, bottom, ink, trim = t["top"], t["bottom"], t["ink"], t["trim"]
    tor = Strip(384)
    tor.paste(vgrad(tor.w, tor.h, top, bottom, t.get("mid"), t.get("bias", 1.0)))
    # big: the great egret diving across the lower body, the flock above it running off the top
    front = art_piece("koson_herons.png", 196, ink, boost=1.5)
    tor.im.alpha_composite(front, (int((64 + 60) * S - front.width / 2), int(tor.h - front.height + 10 * S)))
    back = art_piece("koson_herons.png", 190, ink, flip=True, boost=1.5)
    tor.im.alpha_composite(back, (int((256 + 62) * S - back.width / 2), int(tor.h - back.height + 10 * S)))
    tor.d = ImageDraw.Draw(tor.im)
    for sx in (32, 224):
        tor.rect(sx - 1.5, 30, sx + 1.5, 128, rgba(trim))
    tor.line([(64 + 42, -2), (64 + 64, 22), (64 + 86, -2)], rgba(trim), 5)
    tor.line([(256 + 46, -2), (256 + 64, 8), (256 + 82, -2)], rgba(trim), 4)
    arm = Strip(256)
    arm.paste(vgrad(arm.w, arm.h, top, lerp(top, bottom, 0.3)))
    arm.rect(0, SLEEVE - 5, 256, SLEEVE, rgba(trim))
    sleeve_mask(arm, SLEEVE)
    leg = Strip(256)
    leg.paste(vgrad(leg.w, leg.h, t.get("shorts", bottom), lerp(t.get("shorts", bottom), (0, 0, 0), 0.2)))
    leg.rect(222, 0, 230, SHORTS, rgba(trim))
    return tor, arm, leg, {"num": t.get("num", ink), "numStroke": t.get("numStroke", trim), "upper": top, "numX": 64 + 94, "numY": 66, "numPx": 56}

def draw_crown(d, cx, cy, w, gold, dark, jewel):
    """A royal crown, flat and bold: a band with jewels, five points topped with balls, a dark outline."""
    h = w * 0.62
    x0, x1 = cx - w / 2, cx + w / 2
    band_top, band_bot = cy + h * 0.18, cy + h * 0.5
    pts = [(x0, band_bot), (x0, cy - h * 0.1), (cx - w * 0.3, band_top - h * 0.05), (cx - w * 0.25, cy - h * 0.38),
           (cx - w * 0.12, band_top - h * 0.12), (cx, cy - h * 0.5), (cx + w * 0.12, band_top - h * 0.12),
           (cx + w * 0.25, cy - h * 0.38), (cx + w * 0.3, band_top - h * 0.05), (x1, cy - h * 0.1), (x1, band_bot)]
    P = [(x * S, y * S) for x, y in pts]
    d.polygon(P, fill=dark)  # (the outline: the shape drawn a little bigger in dark first)
    d.line(P + [P[0]], fill=dark, width=int(2.4 * S), joint="curve")
    inner = [(x, y) for x, y in pts]
    d.polygon([(x * S, y * S) for x, y in inner], fill=gold)
    d.rectangle([x0 * S, band_top * S, x1 * S, band_bot * S], fill=gold, outline=dark, width=int(1.0 * S))
    for k, (bx, by) in enumerate(((x0, cy - h * 0.1), (cx - w * 0.25, cy - h * 0.38), (cx, cy - h * 0.5), (cx + w * 0.25, cy - h * 0.38), (x1, cy - h * 0.1))):
        r = w * (0.07 if k == 2 else 0.055)
        d.ellipse([(bx - r) * S, (by - r) * S, (bx + r) * S, (by + r) * S], fill=gold, outline=dark, width=int(0.9 * S))
    for k in range(3):
        jx = cx + (k - 1) * w * 0.28
        jy = (band_top + band_bot) / 2
        r = w * (0.07 if k == 1 else 0.05)
        d.polygon([((jx) * S, (jy - r) * S), ((jx + r) * S, jy * S), (jx * S, (jy + r) * S), ((jx - r) * S, jy * S)], fill=jewel, outline=dark)


def lattice(d, x0, y0, x1, y1, gold, back):
    """A palace lattice band (the geometric patterning on palace eaves and windows): a gold band,
    a chain of interlocking diamonds in it, framed top and bottom."""
    d.rectangle([x0 * S, y0 * S, x1 * S, y1 * S], fill=back)
    h = y1 - y0
    cy = (y0 + y1) / 2
    step = h * 1.1
    x = x0
    while x < x1 + step:
        d.polygon([(x * S, cy * S), ((x + step / 2) * S, (y0 + h * 0.18) * S), ((x + step) * S, cy * S), ((x + step / 2) * S, (y1 - h * 0.18) * S)], outline=gold, width=max(1, int(0.9 * S)))
        d.ellipse([((x + step / 2) - h * 0.1) * S, (cy - h * 0.1) * S, ((x + step / 2) + h * 0.1) * S, (cy + h * 0.1) * S], fill=gold)
        x += step
    d.line([(x0 * S, y0 * S), (x1 * S, y0 * S)], fill=gold, width=max(1, int(1.0 * S)))
    d.line([(x0 * S, y1 * S), (x1 * S, y1 * S)], fill=gold, width=max(1, int(1.0 * S)))


def style_crown(t):
    """The Ulsan Crowns, Gunwoo's league leaders (the owner, 2026-11-26: "lets see the jersey that gun
    woo will have"): a king's crimson with black side panels, gold palace-lattice bands at the collar
    and cuffs, faint tone-on-tone diamonds in the cloth, a big gold crown on the chest over the number."""
    body, dark, gold, jewel = t["body"], t["dark"], t["gold"], t.get("jewel", (60, 200, 230))
    tor = Strip(384)
    tor.paste(vgrad(tor.w, tor.h, lerp(body, (255, 255, 255), 0.05), lerp(body, (0, 0, 0), 0.35)))
    # tone-on-tone diamonds
    pat = Image.new("RGBA", (tor.w, tor.h), (0, 0, 0, 0))
    pd = ImageDraw.Draw(pat)
    ink = lerp(body, (0, 0, 0), 0.22) + (255,)
    for row, y in enumerate(range(8, 132, 10)):
        for x in range(-6 + (row % 2) * 6, 392, 12):
            pd.polygon([(x * S, (y - 4) * S), ((x + 4) * S, y * S), (x * S, (y + 4) * S), ((x - 4) * S, y * S)], outline=ink, width=int(0.6 * S))
    tor.paste(pat)
    # black side panels, edged in gold
    for c in (32, 224, 32 + 384):
        tor.poly([(c - 22, 128), (c + 22, 128), (c + 12, 36), (c - 12, 36)], rgba(dark))
        tor.line([(c - 22, 128), (c - 12, 36)], rgba(gold), 1.1)
        tor.line([(c + 22, 128), (c + 12, 36)], rgba(gold), 1.1)
    # the collar: a palace lattice band round the neck, a gold V
    d = ImageDraw.Draw(tor.im)
    lattice(d, 0, 0, 384, 9, rgba(gold), rgba(dark))
    tor.d = ImageDraw.Draw(tor.im)
    tor.poly([(64 + 46, 0), (64 + 64, 20), (64 + 82, 0)], rgba(dark))
    tor.line([(64 + 44, 0), (64 + 64, 22), (64 + 84, 0)], rgba(gold), 2.2)
    # the crown on the chest (front), smaller between the shoulders (back)
    draw_crown(tor.d, 64 + 64, 40, 34, rgba(gold), rgba((24, 10, 12)), rgba(jewel))
    arm = Strip(256)
    arm.paste(vgrad(arm.w, arm.h, body, lerp(body, (0, 0, 0), 0.25)))
    ad = ImageDraw.Draw(arm.im)
    lattice(ad, 0, SLEEVE - 9, 256, SLEEVE, rgba(gold), rgba(dark))
    arm.d = ImageDraw.Draw(arm.im)
    sleeve_mask(arm, SLEEVE)
    leg = Strip(256)
    leg.paste(vgrad(leg.w, leg.h, dark, lerp(dark, (0, 0, 0), 0.2)))
    leg.rect(214, 0, 226, SHORTS, rgba(body))
    leg.rect(213, 0, 214.5, SHORTS, rgba(gold))
    leg.rect(225.5, 0, 227, SHORTS, rgba(gold))
    ld = ImageDraw.Draw(leg.im)
    lattice(ld, 0, SHORTS - 7, 256, SHORTS, rgba(gold), rgba(dark))
    leg.d = ImageDraw.Draw(leg.im)
    return tor, arm, leg, {"num": gold, "numStroke": (24, 10, 12), "upper": body, "numY": 86, "numPx": 50, "mark": gold, "local": gold}


def style_camp(t):
    """The Skyhawks' winter camp (chapter 5's new faces; the owner, 2026-11-26: "make up a jersey for
    them", with a pink reference): magenta at the shoulders fading through a warm mosaic of little
    triangles into white, magenta side panels and sleeves, a white collar; magenta shorts with a swoosh;
    the number underlined."""
    top, mid, bottom, edge = t["top"], t["mid"], t["bottom"], t["edge"]
    tor = Strip(384)
    tor.paste(vgrad(tor.w, tor.h, top, bottom, mid, 1.0))
    # the mosaic: triangles in the fade's middle, thinning out toward the white
    import random
    rnd = random.Random(3)
    lay = Image.new("RGBA", (tor.w, tor.h), (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    step = 5
    for gy in range(28, 118, step):
        dens = 1 - abs((gy - 70) / 48.0)
        for gx in range(0, 384, step):
            if rnd.random() > 0.25 + dens * 0.55:
                continue
            light = rnd.random() < 0.5
            c = (255, 255, 255, int(70 + 60 * rnd.random())) if light else rgba(lerp(top, (0, 0, 0), 0.15), int(60 + 70 * rnd.random()))
            x, y = gx, gy
            pts = [(x, y), (x + step, y), (x, y + step)] if rnd.random() < 0.5 else [(x + step, y), (x + step, y + step), (x, y + step)]
            d.polygon([(px_ * S, py_ * S) for px_, py_ in pts], fill=c)
    tor.paste(lay)
    for c in (32, 224, 32 + 384):  # side panels
        tor.poly([(c - 12, 0), (c + 12, 0), (c + 9, 128), (c - 9, 128)], rgba(edge))
    tor.line([(64 + 44, 0), (64 + 64, 12), (64 + 84, 0)], rgba((250, 250, 250)), 3.2)
    tor.poly([(64 + 50, 0), (64 + 58, 0), (64 + 62, 8)], rgba((250, 250, 250)))  # the collar's tips
    tor.poly([(64 + 78, 0), (64 + 70, 0), (64 + 66, 8)], rgba((250, 250, 250)))
    arm = Strip(256)
    arm.paste(vgrad(arm.w, arm.h, edge, lerp(edge, (0, 0, 0), 0.2)))
    arm.rect(0, SLEEVE - 4, 256, SLEEVE, rgba((250, 250, 250)))
    sleeve_mask(arm, SLEEVE)
    leg = Strip(256)
    leg.paste(vgrad(leg.w, leg.h, edge, lerp(edge, (0, 0, 0), 0.3)))
    sw = Image.new("RGBA", (leg.w, leg.h), (0, 0, 0, 0))
    sd = ImageDraw.Draw(sw)
    for k in range(3):
        sd.arc([(150 + k * 6) * S, (8 + k * 4) * S, (260 + k * 6) * S, (90 + k * 4) * S], 180, 260, fill=rgba(lerp(edge, (255, 255, 255), 0.35 - k * 0.08)), width=int((3 - k * 0.6) * S))
    leg.paste(sw)
    return tor, arm, leg, {"num": (255, 255, 255), "numStroke": lerp(edge, (0, 0, 0), 0.2), "upper": top, "underline": (255, 255, 255), "numY": 74}


def style_jacket(t):
    """Coaching gear (the owner, 2026-11-26: "give the coaches like coaching gear like an athletic
    jacket"): a zip-up track jacket in the team's colour, a contrasting yoke and stand collar, two stripes
    down each full sleeve, ribbed cuffs and hem, COACH across the back; long track pants with two
    stripes down the side and ribbed ankles."""
    body, yoke, stripe = t["body"], t["yoke"], t["stripe"]
    tor = Strip(384)
    tor.paste(vgrad(tor.w, tor.h, lerp(body, (255, 255, 255), 0.06), lerp(body, (0, 0, 0), 0.3)))
    tor.rect(0, 0, 384, 18, rgba(yoke))  # the yoke over the shoulders
    tor.line([(0, 18), (384, 18)], rgba(stripe), 1.2)
    tor.rect(64 + 38, 0, 64 + 90, 6, rgba(lerp(yoke, (0, 0, 0), 0.3)))  # the stand collar
    tor.rect(256 + 38, 0, 256 + 90, 6, rgba(lerp(yoke, (0, 0, 0), 0.3)))
    tor.rect(64 + 63.2, 6, 64 + 64.8, 120, rgba((210, 210, 215)))  # the zip
    tor.rect(64 + 61.5, 9, 64 + 66.5, 16, rgba((230, 230, 235)))  # its pull
    tor.rect(0, 120, 384, 128, rgba(lerp(body, (0, 0, 0), 0.35)))  # the ribbed hem
    for x in range(0, 384, 3):
        tor.line([(x, 120), (x, 128)], rgba(lerp(body, (0, 0, 0), 0.5)), 0.5)
    for c in (32, 224):  # stripes down the sides
        tor.rect(c - 4, 18, c - 2, 120, rgba(stripe))
        tor.rect(c + 2, 18, c + 4, 120, rgba(stripe))
    coach = text_img("COACH", 15, rgba(stripe), style="Bold", track=1.5)
    place_center(tor, coach, 256 + 64, 44)
    arm = Strip(256)
    arm.paste(vgrad(arm.w, arm.h, body, lerp(body, (0, 0, 0), 0.25)))
    arm.rect(0, 0, 256, 18, rgba(yoke))
    for c in (224,):  # two stripes down the outside of the sleeve, the whole way
        arm.rect(c - 5, 18, c - 2, 116, rgba(stripe))
        arm.rect(c + 2, 18, c + 5, 116, rgba(stripe))
    arm.rect(0, 116, 256, 128, rgba(lerp(body, (0, 0, 0), 0.35)))  # ribbed cuff
    leg = Strip(256)
    leg.paste(vgrad(leg.w, leg.h, lerp(body, (0, 0, 0), 0.15), lerp(body, (0, 0, 0), 0.4)))
    leg.rect(219, 0, 222, 116, rgba(stripe))
    leg.rect(226, 0, 229, 116, rgba(stripe))
    leg.rect(0, 116, 256, 128, rgba(lerp(body, (0, 0, 0), 0.45)))
    return tor, arm, leg, {"num": stripe, "numStroke": None, "upper": yoke, "full": True, "legLen": 128, "noSponsor": True}


def style_training(t):
    """The Skyhawks' winter camp (chapter 5; the owner, 2026-11-26: "make up a jersey for them", then
    "for training camp, dont use the pink one"): club training gear. A heathered grey shirt with the
    Skyhawks' sky blue over the shoulders in a raglan cut, U19 CAMP across the chest, the number white
    outlined in blue; navy shorts with a sky-blue side panel."""
    grey, blue, navy = t["grey"], t["blue"], t["navy"]
    tor = Strip(384)
    tor.paste(vgrad(tor.w, tor.h, lerp(grey, (255, 255, 255), 0.08), lerp(grey, (0, 0, 0), 0.12)))
    # the heather: fine flecks, light and dark
    import random
    rnd = random.Random(9)
    lay = Image.new("RGBA", (tor.w, tor.h), (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    for _ in range(5200):
        x, y = rnd.uniform(0, 384), rnd.uniform(0, 128)
        c = (255, 255, 255, rnd.randint(30, 70)) if rnd.random() < 0.5 else (40, 44, 56, rnd.randint(25, 55))
        d.line([(x * S, y * S), ((x + rnd.uniform(0.6, 1.6)) * S, y * S)], fill=c, width=max(1, int(0.5 * S)))
    tor.paste(lay)
    for fx in (64, 256):  # raglan shoulders in sky blue
        tor.poly([(fx, 0), (fx + 42, 0), (fx, 36)], rgba(blue))
        tor.poly([(fx + 128, 0), (fx + 86, 0), (fx + 128, 36)], rgba(blue))
        tor.line([(fx + 42, 0), (fx, 36)], rgba(navy), 1.2)
        tor.line([(fx + 86, 0), (fx + 128, 36)], rgba(navy), 1.2)
    tor.rect(0, 0, 64, 36, rgba(blue))
    tor.rect(192, 0, 256, 36, rgba(blue))
    tor.d.chord([(64 + 44) * S, -12 * S, (64 + 84) * S, 10 * S], 0, 180, fill=rgba(navy))  # crew neck
    label = text_img("U19 CAMP", 12, rgba(navy), style="Bold", track=1.2)
    place_center(tor, label, 64 + 64, 44)
    arm = Strip(256)
    arm.paste(vgrad(arm.w, arm.h, blue, lerp(blue, (0, 0, 0), 0.15)))
    arm.rect(0, SLEEVE - 4, 256, SLEEVE, rgba(navy))
    sleeve_mask(arm, SLEEVE)
    leg = Strip(256)
    leg.paste(vgrad(leg.w, leg.h, navy, lerp(navy, (0, 0, 0), 0.25)))
    leg.rect(214, 0, 230, SHORTS, rgba(blue))
    return tor, arm, leg, {"num": (255, 255, 255), "numStroke": blue, "upper": blue, "numY": 82, "numPx": 52, "mark": navy, "local": navy}


STYLES = {"panels": style_panels, "fade": style_fade, "cloud": style_cloud, "stripe": style_stripe, "name": style_name, "bolt": style_bolt, "split": style_split, "raglan": style_raglan, "hoop": style_hoop, "mariners": style_mariners, "stormphoto": style_storm_photo, "heron": style_heron, "crown": style_crown, "camp": style_camp, "jacket": style_jacket, "training": style_training}

# ---------------------------------------------------------------------------------------------
# the teams (colours match Config.Story.Kits where the team already had one)
# ---------------------------------------------------------------------------------------------
TEAMS = {
    # Garam Academy, Rui's school: reference 1 (the black-and-orange #12), navy with orange
    "Garam": {"style": "panels", "body": (26, 32, 64), "accent": (255, 124, 28), "trim": (255, 170, 80), "numbers": [4, 7, 2, 11]},
    # the Mokpo Herons: the fade in harbour teal (the owner's pick), red trim for Dongha, ripples
    "Herons": {"style": "fade", "top": (22, 92, 100), "mid": (14, 62, 74), "bottom": (8, 30, 44), "trim": (200, 48, 44), "trim2": (238, 228, 200), "num": (238, 228, 200), "numStroke": (200, 48, 44), "streak": (120, 200, 200), "bias": 1.0, "shorts": (8, 30, 44), "numbers": [4, 10, 3]},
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
    # the Busan Mariners, Kaien's pro team: the owner's wave reference (the black #17), a great
    # white wave over black, teal trim
    "Mariners": {"style": "mariners", "body": (16, 18, 26), "wave": (240, 244, 248), "ink": (16, 18, 26), "accent": (30, 170, 190), "numbers": [10, 5, 7]},
    # the Ulsan Crowns, Gunwoo's league leaders: a king's crimson, black panels, gold lattice and a crown
    "Crowns": {"style": "crown", "body": (150, 18, 34), "dark": (22, 14, 18), "gold": (240, 190, 60), "jewel": (60, 200, 230), "numbers": [8, 4, 1]},
    # the Skyhawks' winter camp (chapter 5): club training gear, a number each (players)
    "Camp": {"style": "training", "grey": (170, 174, 184), "blue": (60, 150, 230), "navy": (22, 30, 56),
             "players": {"ines": 1, "arin": 9, "soyeon": 12, "aoi": 5, "kenji": 14}},
    # (style "camp", the owner's pink reference, is kept for a team later: "save that for a team for later")
    # coaching gear: track jackets and pants in the team's colours (Coach Ryu, Coach Nam, Mr. Bae)
    "SkyhawksCoach": {"style": "jacket", "as": "Skyhawks", "coach": True, "body": (52, 26, 104), "yoke": (246, 246, 250), "stripe": (246, 246, 250)},
    "HeronsCoach": {"style": "jacket", "as": "Herons", "coach": True, "body": (14, 62, 74), "yoke": (8, 30, 44), "stripe": (200, 48, 44)},
    "GaramCoach": {"style": "jacket", "as": "Garam", "coach": True, "body": (26, 32, 64), "yoke": (255, 124, 28), "stripe": (255, 124, 28)},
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
         "Haeoreum": "해오름", "Baekho": "백호", "Cheonghae": "청해", "Ironworks": "대구", "Mariners": "부산", "Crowns": "울산", "Cheongun": "청운", "Foxes": "전주"}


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


# (the owner, 2026-11-26: "we do need some new sponsers": all invented brands, no real company)
# Kit makers: each team's supplier's mark on the chest, a little emblem and a name.
MAKER = {"Garam": "RALLY", "Cheongun": "RALLY", "Foxes": "RALLY", "Thunder": "VANTA", "Storm": "VANTA",
         "Skyhawks": "KITE", "Haeyang": "KITE", "Mariners": "KITE", "Haeoreum": "HANUL", "Cheonghae": "HANUL",
         "Baekho": "HANUL", "Ironworks": "FORGE", "Herons": "FORGE", "Crowns": "VANTA", "Camp": "KITE"}


def emblem(d, kind, x, cy, r, color):
    """A maker's or sponsor's little emblem, `r` px across half, left edge at x."""
    w = max(1, int(r * 0.3))
    if kind == "RALLY":  # a ball with a seam
        d.ellipse([x, cy - r, x + 2 * r, cy + r], outline=color, width=w)
        d.arc([x + r * 0.35, cy - r * 1.5, x + r * 3, cy + r * 0.5], 120, 230, fill=color, width=w)
    elif kind == "VANTA":  # a chevron
        d.polygon([(x, cy - r), (x + r, cy + r * 0.3), (x + 2 * r, cy - r), (x + 2 * r, cy - r * 0.2), (x + r, cy + r), (x, cy - r * 0.2)], fill=color)
    elif kind == "KITE":  # a diamond kite with a tail
        d.polygon([(x + r, cy - r), (x + 2 * r, cy - r * 0.1), (x + r, cy + r * 0.7), (x, cy - r * 0.1)], fill=color)
        d.line([(x + r, cy + r * 0.7), (x + r * 0.6, cy + r * 1.2)], fill=color, width=w)
    elif kind == "HANUL":  # sky: a ring over a horizon line
        d.ellipse([x + r * 0.3, cy - r, x + r * 1.7, cy + r * 0.4], outline=color, width=w)
        d.line([(x, cy + r * 0.7), (x + 2 * r, cy + r * 0.7)], fill=color, width=w)
    elif kind == "FORGE":  # an anvil
        d.polygon([(x, cy - r * 0.6), (x + 2 * r, cy - r * 0.6), (x + 1.6 * r, cy), (x + 1.3 * r, cy), (x + 1.5 * r, cy + r), (x + 0.5 * r, cy + r), (x + 0.7 * r, cy), (x + 0.2 * r, cy - r * 0.2)], fill=color)
    elif kind == "fish":
        d.ellipse([x, cy - r * 0.55, x + 1.5 * r, cy + r * 0.55], fill=color)
        d.polygon([(x + 1.3 * r, cy), (x + 2 * r, cy - r * 0.6), (x + 2 * r, cy + r * 0.6)], fill=color)
    elif kind == "bolt":
        d.polygon([(x + r * 1.2, cy - r), (x + r * 0.3, cy + r * 0.1), (x + r, cy + r * 0.1), (x + r * 0.6, cy + r), (x + r * 1.7, cy - r * 0.2), (x + r * 1.0, cy - r * 0.2)], fill=color)
    elif kind == "wing":
        for k in range(3):
            d.polygon([(x, cy + r * 0.4), (x + 2 * r, cy - r + k * r * 0.45), (x + 2 * r, cy - r * 0.7 + k * r * 0.45)], fill=color)
    elif kind == "anchor":
        d.line([(x + r, cy - r), (x + r, cy + r)], fill=color, width=w)
        d.line([(x + r * 0.4, cy - r * 0.5), (x + r * 1.6, cy - r * 0.5)], fill=color, width=w)
        d.arc([x, cy - r * 0.2, x + 2 * r, cy + r * 1.1], 20, 160, fill=color, width=w)
    elif kind == "nut":  # a hex nut
        pts = [(x + r + math.cos(math.radians(a)) * r, cy + math.sin(math.radians(a)) * r) for a in range(0, 360, 60)]
        d.polygon(pts, fill=color)
        d.ellipse([x + r * 0.55, cy - r * 0.45, x + r * 1.45, cy + r * 0.45], fill=(0, 0, 0, 0))
    elif kind == "crownlet":  # a little crown
        d.polygon([(x, cy + r * 0.7), (x, cy - r * 0.6), (x + r * 0.5, cy), (x + r, cy - r), (x + r * 1.5, cy), (x + 2 * r, cy - r * 0.6), (x + 2 * r, cy + r * 0.7)], fill=color)
    elif kind == "flame":
        d.polygon([(x + r, cy - r), (x + r * 1.7, cy + r * 0.2), (x + r * 1.3, cy + r), (x + r * 0.7, cy + r), (x + r * 0.3, cy + r * 0.2), (x + r * 0.8, cy - r * 0.2)], fill=color)


def wordmark(txt, kind, px, color, style="Bold", track=0.6):
    """A brand's name with its emblem in front, `px` tall (strip units)."""
    f = font(px * S, style)
    bb = f.getbbox(txt)
    tw = bb[2] - bb[0] + int(track * S) * (len(txt) - 1)
    r = px * 0.55 * S
    h = int(max(bb[3] - bb[1], 2 * r) + 2 * S)
    im = Image.new("RGBA", (int(2 * r + 3 * S + tw + 2 * S), h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    emblem(d, kind, 0, h / 2, r, color)
    x = 2 * r + 3 * S
    for ch in txt:
        cb = f.getbbox(ch)
        d.text((x - cb[0], (h - (bb[3] - bb[1])) / 2 - bb[1]), ch, font=f, fill=color)
        x += (cb[2] - cb[0]) + int(track * S) if ch != " " else f.getlength(" ")
    return im.crop(im.getbbox())


def brand(color, team=None):
    """The team's kit maker's mark (MAKER): its emblem and name, small."""
    m = MAKER.get(team or "", "RALLY")
    return wordmark(m, m, 6.5, color)


# The pro teams' shirt sponsors (club volleyball's chest wordmark): invented, each with its emblem.
# Front: across the chest over the number; back: across the shoulders.
SPONSOR = {
    "Herons": ("MOKPO FISH MARKET", "fish", "front"),  # (their gym's an old fish market)
    "Storm": ("VOLTRA", "bolt", "back"),  # an energy drink
    "Skyhawks": ("AERIS AIR", "wing", "front"),
    "Mariners": ("BADA LOGISTICS", "anchor", "back"),  # (bada: the sea)
    "Ironworks": ("IRONHILL STEEL", "nut", "back"),
    "Foxes": ("FOXFIRE RAMEN", "flame", "front"),
    "Crowns": ("DYNASTY MOTORS", "crownlet", "back"),
}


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

    # the shirt sponsor (pro teams): across the chest over the number, or the shoulders at the back
    sp = None if info.get("noSponsor") else SPONSOR.get(spec["team"])
    if sp:
        txt, kind, where = sp
        cx, cy, maxw = (64 + 64, 50, 104) if where == "front" else (256 + 64, 22, 104)
        ink = under(cx - 30, cx + 30, cy - 4, cy + 4)
        wm = wordmark(txt, kind, 7.5, rgba(ink, 245))
        if wm.width > maxw * S:
            wm = wm.resize((int(maxw * S), int(wm.height * maxw * S / wm.width)), Image.LANCZOS)
        tor.im.alpha_composite(wm, (int(cx * S - wm.width / 2), int(cy * S - wm.height / 2)))
    if spec["style"] == "mariners":
        ln = local_name(spec["team"], rgba(under(64 + 12, 64 + 40, 22, 36), 245))
        if ln:
            ln = ln.resize((int(ln.width * 1.5), int(ln.height * 1.5)), Image.LANCZOS)
            tor.im.alpha_composite(ln, (int((64 + 12) * S), int(22 * S)))
        return
    b = brand(rgba(info.get("mark") or under(64 + 14, 64 + 42, 28, 38), 235), spec["team"])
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


# ---------------------------------------------------------------------------------------------
# motifs (the owner's second round of references, 2026-11-26: the best kits carry one big line-art
# picture across the shirt, a dragon, a breaking wave, tribal flowers): each team's own, from what
# its name means. Drawn as lines on a layer over the torso strip (front and back alike), and
# kept off the number's middle by the number drawn after.
# ---------------------------------------------------------------------------------------------

def _ln(d, pts, c, w):
    d.line([(x * S, y * S) for x, y in pts], fill=c, width=max(1, int(w * S)), joint="curve")


def _arc(d, cx, cy, r, a0, a1, c, w):
    d.arc([(cx - r) * S, (cy - r) * S, (cx + r) * S, (cy + r) * S], a0, a1, fill=c, width=max(1, int(w * S)))


def motif_waves(d, c):  # Haeyang: breaking waves curling along the lower body
    for base in (64, 256):
        for i, x in enumerate(range(base - 30, base + 150, 34)):
            y = 104 - (i % 2) * 8
            for k, r in enumerate((16, 11, 6)):
                _arc(d, x, y, r, 180, 360 + 40, c, 2.2 - k * 0.5)
            for j in range(5):  # the spray's claws off the crest
                a = math.radians(200 + j * 22)
                _ln(d, [(x + math.cos(a) * 16, y + math.sin(a) * 16), (x + math.cos(a) * 21, y + math.sin(a) * 21 - 2)], c, 1.4)
        _ln(d, [(base - 40, 122), (base + 168, 116)], c, 1.6)


def motif_tiger(d, c):  # Baekho, the white tiger: tapering stripes in from both sides
    for sx in (32, 224, 32 + 384):
        for k, y in enumerate((44, 62, 80, 98, 114)):
            ln = 44 + (k % 2) * 16
            for side in (-1, 1):
                x0 = sx + side * 8
                pts = [(x0, y - 3), (x0 + side * ln * 0.55, y - 5), (x0 + side * ln, y + 1), (x0 + side * ln * 0.5, y + 1.5), (x0, y + 3)]
                d.polygon([(x * S, yy * S) for x, yy in pts], fill=c)


def motif_rays(d, c):  # Haeoreum, sunrise: a sun on the hem, rays fanning up
    for cx in (128, 320):
        _arc(d, cx, 128, 18, 180, 360, c, 2.4)
        for j in range(11):
            a = math.radians(192 + j * 15.6)
            _ln(d, [(cx + math.cos(a) * 24, 128 + math.sin(a) * 24), (cx + math.cos(a) * (50 + (j % 2) * 14), 128 + math.sin(a) * (50 + (j % 2) * 14))], c, 2.2 if j % 2 else 1.4)


def motif_clouds(d, c):  # Cheongun, blue cloud: cloud scrolls
    for cx, cy, sc in ((84, 104, 1.0), (176, 96, 0.8), (276, 106, 1.0), (360, 92, 0.75), (20, 90, 0.8)):
        for dx, r in ((-12, 7), (0, 10), (12, 7)):
            _arc(d, cx + dx * sc, cy, r * sc, 180, 360, c, 1.8)
        _ln(d, [(cx - 22 * sc, cy), (cx + 22 * sc, cy)], c, 1.8)
        _arc(d, cx + 22 * sc, cy + 5 * sc, 5 * sc, 270, 90, c, 1.6)
        _arc(d, cx - 22 * sc, cy - 5 * sc, 5 * sc, 90, 270, c, 1.6)


def motif_swirl(d, c):  # Cheonghae, the blue sea: whirlpools
    for cx, cy in ((100, 100), (164, 112), (292, 96), (356, 112), (32, 104), (224, 104)):
        r = 14
        a = 0
        pts = []
        while r > 1.5:
            pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
            a += 0.35
            r -= 0.35
        _ln(d, pts, c, 1.6)


def motif_river(d, c):  # Garam, the river: long flowing lines slanting across
    for k in range(7):
        pts = []
        for x in range(-10, 400, 6):
            y = 52 + k * 11 + math.sin((x + k * 20) / 22) * 5 + (x / 384) * 18
            pts.append((x, y))
        _ln(d, pts, c, 1.4 + (k % 3) * 0.5)


def motif_feathers(d, c):  # the Skyhawks: feathers sweeping up from the sides
    for sx, flip in ((32, 1), (224, -1), (416, 1)):
        for k in range(6):
            y = 120 - k * 13
            x0 = sx - flip * 6
            x1 = sx + flip * (40 + k * 5)
            y1 = y - 22
            _ln(d, [(x0, y), ((x0 + x1) / 2, y - 6), (x1, y1)], c, 1.8)
            for t in (0.35, 0.55, 0.75):  # barbs
                bx = x0 + (x1 - x0) * t
                by = y + (y1 - y) * t - 4
                _ln(d, [(bx, by), (bx - flip * 6, by + 7)], c, 1.0)
            for side in (-1, 1):
                _ln(d, [(sx - flip * 8, 128 - k * 2), (sx + side * 10, 128 - k * 2 - 6)], c, 0.8)


def motif_bolts(d, c):  # Byeorak, the thunderbolt: forked lightning down the sides
    for sx in (40, 216, 40 + 384, 120, 300):
        pts = [(sx, 0), (sx - 6, 26), (sx + 4, 30), (sx - 4, 60), (sx + 6, 64), (sx - 2, 96)]
        _ln(d, pts, c, 2.6)
        _ln(d, [(sx + 4, 30), (sx + 16, 46), (sx + 12, 50), (sx + 22, 66)], c, 1.6)
        _ln(d, [(sx - 4, 60), (sx - 16, 76), (sx - 12, 80), (sx - 20, 96)], c, 1.6)


def motif_gears(d, c):  # the Ironworks: gears at the sides and hem
    for cx, cy, r in ((32, 100, 16), (224, 100, 16), (416, 100, 16), (92, 118, 10), (164, 118, 10), (284, 118, 10), (356, 118, 10)):
        _arc(d, cx, cy, r, 0, 360, c, 1.8)
        _arc(d, cx, cy, r * 0.4, 0, 360, c, 1.4)
        for j in range(10):
            a = math.radians(j * 36)
            _ln(d, [(cx + math.cos(a) * r, cy + math.sin(a) * r), (cx + math.cos(a) * (r + 4), cy + math.sin(a) * (r + 4))], c, 2.6)


def motif_flames(d, c):  # the Foxes: fox-fire flames licking up from the hem
    for x in range(-8, 400, 22):
        h = 30 + (x * 7 % 23)
        pts = [(x, 128), (x + 4, 128 - h * 0.5), (x - 2, 128 - h * 0.75), (x + 8, 128 - h), (x + 10, 128 - h * 0.6), (x + 16, 128 - h * 0.45), (x + 14, 128)]
        _ln(d, pts, c, 1.6)


def motif_ripples(d, c):  # the Herons: ripples on still water, a heron's stillness
    for cx, cy in ((110, 108), (300, 100), (20, 112), (212, 116), (364, 118)):
        for k, r in enumerate((6, 12, 19, 27)):
            d.ellipse([(cx - r) * S, (cy - r * 0.35) * S, (cx + r) * S, (cy + r * 0.35) * S], outline=c, width=max(1, int((1.6 - k * 0.25) * S)))


def motif_storm(d, c):  # the Storm: sharp lightning forking off the band down to the hem
    import random
    rnd = random.Random(11)

    def bolt(x, y, length, w, depth, lean):
        pts = [(x, y)]
        left = length
        while left > 0:
            seg = rnd.uniform(6, 11)
            x += rnd.uniform(-7, 7) + lean * seg * 0.3
            y += seg
            left -= seg
            pts.append((x, y))
            if depth < 1 and rnd.random() < 0.3:
                bolt(x, y, length * 0.4, w * 0.55, depth + 1, rnd.choice((-1.4, 1.4)))
        _ln(d, pts, c, w)
        _ln(d, pts, (255, 252, 235, 255), w * 0.38)  # (a white-hot core)
        if depth == 0:  # sparks at the strike's end
            for k in range(5):
                a = rnd.uniform(-math.pi, 0)
                _ln(d, [(x, y), (x + math.cos(a) * rnd.uniform(3, 7), y + math.sin(a) * rnd.uniform(3, 7))], c, 0.9)

    for x0 in (20, 104, 168, 214, 296, 360):
        bolt(x0, 44 + rnd.uniform(-4, 4), rnd.uniform(56, 78), 2.4, 0, rnd.uniform(-0.6, 0.6))

MOTIFS = {"storm": motif_storm, "waves": motif_waves, "tiger": motif_tiger, "rays": motif_rays, "clouds": motif_clouds, "swirl": motif_swirl,
          "river": motif_river, "feathers": motif_feathers, "bolts": motif_bolts, "gears": motif_gears, "flames": motif_flames, "ripples": motif_ripples}
TEAM_MOTIF = {  # team -> (motif, its ink, how strong[, glow])
    "Storm": ("storm", (255, 222, 60), 255, True),
    "Herons": ("ripples", (180, 230, 225), 120),
    "Haeyang": ("waves", (24, 44, 92), 150), "Baekho": ("tiger", (70, 70, 78), 255), 
    "Cheongun": ("clouds", (36, 70, 190), 80), "Cheonghae": ("swirl", (245, 250, 250), 90), "Garam": ("river", (255, 124, 28), 70),
    "Skyhawks": ("feathers", (255, 255, 255), 110), "Thunder": ("bolts", (240, 190, 50), 170), "Ironworks": ("gears", (170, 70, 40), 150),
    "Foxes": ("flames", (255, 220, 120), 120), 
}


def draw_motif(tor, team):
    m = TEAM_MOTIF.get(team)
    if not m:
        return
    fn, ink, alpha = MOTIFS[m[0]], m[1], m[2]
    lay = Image.new("RGBA", (tor.w + 64 * S, tor.h), (0, 0, 0, 0))  # (a strip's width more: the wrap past the back)
    fn(ImageDraw.Draw(lay), (ink[0], ink[1], ink[2], 255))
    if len(m) > 3 and m[3]:  # a glow round the lines: a wide blurred copy under them
        glow = lay.filter(ImageFilter.GaussianBlur(2.6 * S))
        ga = np.asarray(glow.split()[3]).astype(np.float32) * 3.0
        glow.putalpha(Image.fromarray(np.clip(ga, 0, 255).astype(np.uint8)))
        glow.alpha_composite(lay)
        lay = glow
    wrap = lay.crop((tor.w, 0, tor.w + 64 * S, tor.h))
    lay = lay.crop((0, 0, tor.w, tor.h))
    lay.alpha_composite(wrap, (0, 0))
    a = np.asarray(lay.split()[3]).astype(np.float32) * (alpha / 255.0)
    a = np.minimum(a, np.asarray(tor.im.split()[3]).astype(np.float32))
    lay.putalpha(Image.fromarray(a.astype(np.uint8)))
    tor.im.alpha_composite(lay)
    tor.d = ImageDraw.Draw(tor.im)


def build(team, spec, number=None):
    spec = dict(spec, team=spec.get("as", team))
    tor, arm, leg, info = STYLES[spec["style"]](spec)
    draw_motif(tor, team)
    # numbers: big and outlined on the front and back, small on the shorts
    num_small = None
    if number is not None:
        npx = info.get("numPx", 64)
        ny = info.get("numY", 76)
        fill = info["num"]
        outline = info.get("numStroke")
        if outline is None:
            outline = lerp(info["upper"], (0, 0, 0), 0.6) if luma(fill) > luma(info["upper"]) else (245, 245, 245)
        sp = SPONSOR.get(team)
        if sp and sp[2] == "front":
            ny, npx = ny + 8, npx - 8
        place_center(tor, big_number(number, npx, fill, outline), info.get("numX", 64 + 64), ny)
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
    ImageDraw.Draw(m).rectangle([0, 0, leg.w, info.get("legLen", SHORTS) * S], fill=255)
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
        if spec.get("players"):  # one each, by the story character's id
            for pid, n in spec["players"].items():
                shirt, pants = build(team, spec, n)
                shirt.save(os.path.join(OUT, "%s_%s.png" % (team, pid)))
                pants.save(os.path.join(OUT, "%s_%s_pants.png" % (team, pid)))
            print(team, "ok")
            continue
        if spec.get("coach"):  # the jacket, under its team's name: <Team>_Coach
            shirt, pants = build(team, spec, None)
            shirt.save(os.path.join(OUT, "%s_Coach.png" % spec["as"]))
            pants.save(os.path.join(OUT, "%s_Coach_pants.png" % spec["as"]))
            print(team, "ok")
            continue
        for role, n in zip(ROLES, spec["numbers"]):
            shirt, pants = build(team, spec, n)
            shirt.save(os.path.join(OUT, "%s_%s.png" % (team, role)))
            pants.save(os.path.join(OUT, "%s_%s_pants.png" % (team, role)))
        print(team, "ok")


if __name__ == "__main__":
    main(sys.argv[1:])
