#!/usr/bin/env python3
"""Cuts the Dumbbell Nebula (M27) out of the photo for the menu bar icon, the in-app character and the app icon.

    python3 tools/bake-nebula.py <photo.jpg>

Writes assets/nebula.png (transparent cut-out, animated by Sources/App/NebulaArt.swift) and assets/character.png
(app icon picture). Needs numpy, scipy and Pillow. The photo (950 x 1026, not in the repo):
    https://commons.wikimedia.org/wiki/File:M27_-_32-inch_Schulman_Telescope,_Mount_Lemmon.jpg
    Adam Block/Steward Observatory/University of Arizona, CC BY-SA 3.0 US. The two pictures made here are too.
    (Only this size is free to use; the larger versions elsewhere are not.)
"""
import sys
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd
from scipy.interpolate import splev, splprep

# The nebula's edge in the photo, clockwise from the top: round body, outer shells on both sides, narrow waist between.
EDGE = [(470, 203), (560, 198), (650, 200), (730, 232), (800, 284), (850, 345), (868, 425), (850, 500), (800, 566), (738, 632),
        (700, 690), (645, 755), (560, 808), (470, 834), (385, 838), (290, 826), (200, 795), (130, 752), (84, 685), (68, 610),
        (80, 540), (118, 482), (178, 425), (228, 345), (295, 270), (375, 224)]
BOX = (6, 126, 930, 910)       # what the cut-out keeps: room for the wisps and for particles flying out
WIDTH = 360

photo = np.asarray(Image.open(sys.argv[1]).convert('RGB')) / 255.0
assert photo.shape[:2] == (1026, 950), 'expected the 950 x 1026 photo'

# Distance to the edge, positive inside.
x, y = splev(np.linspace(0, 1, 2000), splprep(np.array(EDGE + EDGE[:1], float).T, s=0, per=True)[0])
mask = Image.new('L', (950, 1026), 0)
ImageDraw.Draw(mask).polygon(list(zip(x, y)), fill=255)
mask = np.asarray(mask) > 0
far = nd.distance_transform_edt(mask) - nd.distance_transform_edt(~mask)

# Tone down the stars (the app adds its own moving ones) and lift the picture so it reads at 26 points.
calm = nd.gaussian_filter(nd.median_filter(photo, (7, 7, 1)), (1, 1, 0))
star = np.clip(((photo - calm).max(-1) - 0.10) / 0.10, 0, 1)
star = nd.gaussian_filter(nd.grey_dilation(star, size=(3, 3)), 0.7)[..., None]
art = photo * (1 - star * 0.8) + calm * star * 0.8
grey = art.mean(-1, keepdims=True)
art = np.clip((grey + (art - grey) * 1.06) * 1.10, 0, 1)

# No cut line: the pale shells simply melt into whatever is behind them, over a wide band. Only the red gas glows past the
# edge, as wisps that thin out into nothing (black sky never shows, since the glow is as see-through as it is dark).
def ramp(v, lo, hi):
    v = np.clip((v - lo) / (hi - lo), 0, 1)
    return v * v * (3 - 2 * v)
solid = ramp(far, -8, 62)[..., None] * 0.94
soft = nd.gaussian_filter(calm, (3, 3, 0))
red = ramp(soft[..., 0] - soft[..., 1:].mean(-1), 0.10, 0.30) * ramp(far, -82, 10)
glow = np.clip(art * red[..., None], 0, 1)
rgb = art * solid + glow * (1 - solid)
alpha = solid[..., 0] + (1 - solid[..., 0]) * glow.max(-1)

x0, y0, x1, y1 = BOX
rgba = np.dstack([rgb, alpha])[y0:y1, x0:x1]                            # premultiplied, so scaling keeps clean edges
size = (WIDTH, round(WIDTH * (y1 - y0) / (x1 - x0)))
small = np.dstack([np.asarray(Image.fromarray(rgba[..., k].astype('f4')).resize(size, Image.LANCZOS)) for k in range(4)])
small[..., :3] /= np.maximum(small[..., 3:], 1e-3)
Image.fromarray((np.clip(small, 0, 1) * 255).round().astype('u1')).save('assets/nebula.png', optimize=True)

# App icon: the photo itself, squared around the nebula.
cx, cy, half = 468, 518, 468
Image.fromarray((photo[cy - half:cy + half, cx - half:cx + half] * 255).round().astype('u1')).resize((1024, 1024), Image.LANCZOS)\
    .save('assets/character.png', optimize=True)
print('assets/nebula.png', size, '· assets/character.png 1024 x 1024')
