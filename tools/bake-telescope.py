"""Cuts the James Webb Space Telescope out of a picture on black and makes the menu bar icon from it.

    python3 tools/bake-telescope.py <picture 698 x 532>

The picture is NASA's (public domain), cropped to 698 x 532:
https://commons.wikimedia.org/wiki/File:James_Webb_Space_Telescope_2009_top.jpg

Writes assets/telescope.png and assets/telescope@2x.png, each drawn for exactly its own pixels.
Needs numpy, scipy and Pillow.
"""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage as nd

HEIGHT = 30        # points; the menu bar is 33 on a MacBook with a notch
TOP = 28           # above it only a mast wire, which leaves the picture

pic = np.asarray(Image.open(sys.argv[1]).convert('RGB')).astype(float) / 255
light = pic @ [.3, .6, .1]

# The telescope is what is not black sky. Small black spots are its own shadows.
black = pic.max(-1) <= 8 / 255
parts, n = nd.label(black)
sizes = nd.sum(black, parts, range(1, n + 1))
solid = ~np.isin(parts, 1 + np.flatnonzero(sizes > 80))

# The gold mirror, and the hairlines between its 18 segments: they decide whether it still reads as a honeycomb.
gold = nd.binary_closing(nd.binary_opening((pic[..., 0] - pic[..., 2] > .086) & (light > .25), iterations=2), iterations=3)
gold[390:] = False
gold = nd.binary_fill_holes(gold | (light > .8) & nd.binary_dilation(gold, iterations=14))
line = (nd.grey_closing(light, size=(9, 9)) - light) * gold
line = nd.binary_opening(line > .02, np.ones((2, 2))) & nd.binary_erosion(nd.binary_closing(gold, iterations=6), iterations=3)


def bake(scale):
    h = HEIGHT * scale
    ys, xs = np.nonzero(solid[TOP:])
    box = slice(TOP, TOP + ys.max() + 1), slice(xs.min(), xs.max() + 1)
    k = (box[0].stop - box[0].start) / h                     # photo pixels per icon pixel
    w = round((box[1].stop - box[1].start) / k / scale) * scale

    lift = np.where(gold, .80, .80 - .34 * np.exp(-(light / .22) ** 2))
    c = pic ** lift[..., None]                               # the dark struts most, or they vanish on a dark bar
    grey = c.mean(-1, keepdims=True)
    c = np.where(gold[..., None], grey + (c - grey) * 1.6, grey + (c - grey) * 1.25)
    c[gold] *= [1.14, 1.04, .82]
    gap = nd.gaussian_filter(nd.binary_dilation(line, iterations=max(1, round(k * .22))).astype(float), k * .12)
    c *= 1 - .68 * np.clip(gap, 0, 1)[..., None]
    c = np.clip(c, 0, 1)

    a = solid.astype(float)
    layers = [c[..., i] ** 2.2 * a for i in range(3)] + [a]  # averaged as light, not as sRGB numbers
    small = np.dstack([np.asarray(Image.fromarray(l[box].astype('f4')).resize((w, h), Image.LANCZOS)) for l in layers])
    alpha = np.clip(small[..., 3], 0, 1)
    rgb = np.clip(small[..., :3] / np.maximum(alpha, .02)[..., None], 0, 1) ** (1 / 2.2)
    soft = np.dstack([nd.gaussian_filter(rgb[..., i] * alpha, 1) / np.maximum(nd.gaussian_filter(alpha, 1), .02) for i in range(3)])
    rgb = np.clip(rgb + .55 * (rgb - soft), rgb * .7, 1)     # crisp, but no black specks
    return Image.fromarray((np.dstack([rgb, alpha]) * 255).round().astype('u1'))


for scale, name in (1, 'telescope'), (2, 'telescope@2x'):
    icon = bake(scale)
    icon.save(f'assets/{name}.png', optimize=True)
    print(f'assets/{name}.png', icon.size)
