#!/usr/bin/env python3
"""Draw the Scratchpad sticky-note icon and write Resources/AppIcon.icns.
Run from anywhere: python3 scripts/make-icon.py  (needs Pillow; iconutil ships with macOS)."""
import os, subprocess, shutil, tempfile
from PIL import Image, ImageDraw, ImageFilter

S = 2048                      # draw at 2x, downsample to 1024 for clean edges
U = S / 1024
def u(v): return int(v * U)

x0, y0, x1, y1 = u(100), u(100), u(924), u(924)
radius = u(46)
fold = u(250)

def vgrad(box, top, bottom):
    w, h = box[2] - box[0], box[3] - box[1]
    g = Image.new("RGBA", (w, h))
    px = g.load()
    for y in range(h):
        t = y / max(1, h - 1)
        c = tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(4))
        for x in range(w):
            px[x, y] = c
    return g

# Note silhouette: rounded square with the bottom-right corner cut diagonally
mask = Image.new("L", (S, S), 0)
d = ImageDraw.Draw(mask)
d.rounded_rectangle((x0, y0, x1, y1), radius=radius, fill=255)
d.polygon([(x1 - fold, y1 + 2), (x1 + 2, y1 - fold), (x1 + 2, y1 + 2)], fill=0)

canvas = Image.new("RGBA", (S, S), (0, 0, 0, 0))

# Shadow
shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
shadow.paste((0, 0, 0, 120), (0, u(16)), mask)
shadow = shadow.filter(ImageFilter.GaussianBlur(u(22)))
canvas = Image.alpha_composite(canvas, shadow)

# Body gradient
body = Image.new("RGBA", (S, S), (0, 0, 0, 0))
body.paste(vgrad((x0, y0, x1, y1), (222, 222, 226, 255), (170, 170, 176, 255)), (x0, y0))
body.putalpha(mask)
canvas = Image.alpha_composite(canvas, body)

# Adhesive strip across the top, slightly darker
band = Image.new("L", (S, S), 0)
ImageDraw.Draw(band).rectangle((x0, y0, x1, y0 + u(120)), fill=255)
band = Image.composite(band, Image.new("L", (S, S), 0), mask)
band_layer = Image.new("RGBA", (S, S), (70, 70, 78, 55))
band_layer.putalpha(band.point(lambda v: int(v * 55 / 255)))
canvas = Image.alpha_composite(canvas, band_layer)

# Handwritten-style lines
ink = (50, 50, 58, 160)
lines = ImageDraw.Draw(canvas)
for y, right in [(330, 800), (440, 760), (550, 810), (660, 640)]:
    lines.rounded_rectangle((u(190), u(y), u(right), u(y + 26)), radius=u(13), fill=ink)

# Folded corner flap (reflection of the cut corner)
flap_mask = Image.new("L", (S, S), 0)
ImageDraw.Draw(flap_mask).polygon([(x1 - fold, y1), (x1, y1 - fold), (x1 - fold, y1 - fold)], fill=255)
flap_col = Image.new("RGBA", (S, S), (0, 0, 0, 0))
flap_col.paste(vgrad((x1 - fold, y1 - fold, x1, y1), (132, 132, 140, 255), (190, 190, 198, 255)),
               (x1 - fold, y1 - fold))
flap_col.putalpha(flap_mask)
fshadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
fshadow.paste((0, 0, 0, 110), (u(-6), u(-6)), flap_mask)
fshadow = fshadow.filter(ImageFilter.GaussianBlur(u(10)))
canvas = Image.alpha_composite(canvas, fshadow)
canvas = Image.alpha_composite(canvas, flap_col)

icon = canvas.resize((1024, 1024), Image.LANCZOS)

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
out = os.path.join(root, "Resources", "AppIcon.icns")
tmp = tempfile.mkdtemp()
iconset = os.path.join(tmp, "AppIcon.iconset")
os.makedirs(iconset)
for size in (16, 32, 128, 256, 512):
    icon.resize((size, size), Image.LANCZOS).save(os.path.join(iconset, f"icon_{size}x{size}.png"))
    icon.resize((size * 2, size * 2), Image.LANCZOS).save(os.path.join(iconset, f"icon_{size}x{size}@2x.png"))
icon.save(os.path.join(root, "Resources", "icon-preview.png"))
subprocess.run(["iconutil", "-c", "icns", iconset, "-o", out], check=True)
shutil.rmtree(tmp)
print("Wrote", out)
