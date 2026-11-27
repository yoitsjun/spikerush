"""Digit images for a player's own jersey number (the Style tab): 0-9, white, in the kits' number
face (Bahnschrift Bold Condensed). A fill and a fatter stroke version of each: the game lays the
stroke under the fill and tints both with the kit's colours (Decal.Color3), so they show inside a
ViewportFrame too (text on a SurfaceGui doesn't). Writes out/digits/d<n>.png and s<n>.png."""
import os
from PIL import Image, ImageDraw, ImageFont
W, H, SS = 128, 192, 4
f = ImageFont.truetype(r"C:\Windows\Fonts\bahnschrift.ttf", 178 * SS)
try:
    f.set_variation_by_name("Bold Condensed")
except Exception:
    pass
for n in range(10):
    for kind, stroke in (("d", 0), ("s", 9)):
        im = Image.new("RGBA", (W * SS, H * SS), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        d.text((W * SS / 2, H * SS / 2), str(n), font=f, fill=(255, 255, 255, 255), anchor="mm", stroke_width=stroke * SS, stroke_fill=(255, 255, 255, 255))
        im.resize((W, H), Image.LANCZOS).save(os.path.join("out", "digits", "%s%d.png" % (kind, n)))
print("ok")
