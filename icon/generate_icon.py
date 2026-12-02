#!/usr/bin/env python3
"""Generate the King Queen app icon (crown on an emerald card).

Outputs:
  icon.png             512x512  general app icon / window icon
  icon_192.png         192x192  Android launcher icon (legacy)
  icon_adaptive_fg.png 432x432  Android adaptive foreground (transparent)
  icon_adaptive_bg.png 432x432  Android adaptive background
"""

from PIL import Image, ImageDraw, ImageFilter

S = 512
SS = 4  # supersampling

GOLD_LIGHT = (243, 217, 144)
GOLD = (224, 186, 94)
GOLD_DARK = (150, 110, 42)
EMERALD_DARK = (12, 38, 30)
EMERALD = (28, 74, 58)
EMERALD_LIGHT = (44, 104, 80)
CREAM = (247, 238, 209)
RUBY = (179, 50, 74)
JADE = (47, 163, 122)


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def gradient(size, top, bottom):
    img = Image.new("RGB", (1, size), top)
    px = img.load()
    for y in range(size):
        px[0, y] = lerp(top, bottom, y / max(1, size - 1))
    return img.resize((size, size))


def rounded_mask(size, radius):
    mask = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(mask)
    d.rounded_rectangle([0, 0, size - 1, size - 1], radius=radius, fill=255)
    return mask


def crown(draw, cx, cy, w, h, outline=True):
    """Draw a crown centred on (cx, cy) with width w and height h."""
    x0 = cx - w / 2
    x1 = cx + w / 2
    y0 = cy - h / 2
    y1 = cy + h / 2

    # Geometry landmarks (fractions of the crown box).
    band_top = y0 + h * 0.58
    band_bottom = y1
    left_tip = (x0, y0 + h * 0.10)
    mid_tip = (cx, y0)
    right_tip = (x1, y0 + h * 0.10)
    left_valley = (x0 + w * 0.26, y0 + h * 0.46)
    right_valley = (x1 - w * 0.26, y0 + h * 0.46)

    body = [
        (x0, band_top),
        left_tip,
        left_valley,
        mid_tip,
        right_valley,
        right_tip,
        (x1, band_top),
    ]

    if outline:
        draw.polygon(body, fill=GOLD_DARK)
        inset = w * 0.012
        inner = [
            (x0 + inset, band_top),
            (left_tip[0] + inset * 2.2, left_tip[1] + inset * 2.4),
            (left_valley[0], left_valley[1] + inset * 2),
            (mid_tip[0], mid_tip[1] + inset * 3.2),
            (right_valley[0], right_valley[1] + inset * 2),
            (right_tip[0] - inset * 2.2, right_tip[1] + inset * 2.4),
            (x1 - inset, band_top),
        ]
        draw.polygon(inner, fill=GOLD)

    draw.rounded_rectangle(
        [x0, band_top, x1, band_bottom],
        radius=w * 0.055,
        fill=GOLD_DARK if outline else GOLD,
    )
    pad = w * 0.014
    draw.rounded_rectangle(
        [x0 + pad, band_top + pad, x1 - pad, band_bottom - pad],
        radius=w * 0.045,
        fill=GOLD,
    )

    # Highlight along the top of the band.
    draw.rounded_rectangle(
        [x0 + w * 0.06, band_top + h * 0.035, x1 - w * 0.06, band_top + h * 0.075],
        radius=w * 0.02,
        fill=GOLD_LIGHT,
    )

    # Jewels on the band.
    r = w * 0.052
    jy = (band_top + band_bottom) / 2
    for jx, color in ((cx - w * 0.24, JADE), (cx, RUBY), (cx + w * 0.24, JADE)):
        draw.ellipse([jx - r * 1.18, jy - r * 1.18, jx + r * 1.18, jy + r * 1.18], fill=GOLD_DARK)
        draw.ellipse([jx - r, jy - r, jx + r, jy + r], fill=color)
        draw.ellipse(
            [jx - r * 0.45, jy - r * 0.55, jx + r * 0.05, jy - r * 0.05],
            fill=(255, 255, 255, 140) if draw.im.mode == "RGBA" else (235, 245, 238),
        )

    # Pearl tips.
    for tx, ty in (left_tip, mid_tip, right_tip):
        tr = w * 0.043
        draw.ellipse([tx - tr, ty - tr, tx + tr, ty + tr], fill=CREAM)


def build_main(size):
    big = size * SS
    img = gradient(big, EMERALD_LIGHT, EMERALD_DARK).convert("RGBA")
    draw = ImageDraw.Draw(img)

    # Soft radial glow behind the crown.
    glow = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse(
        [big * 0.18, big * 0.16, big * 0.82, big * 0.80],
        fill=(230, 196, 110, 38),
    )
    glow = glow.filter(ImageFilter.GaussianBlur(big * 0.06))
    img = Image.alpha_composite(img, glow)
    draw = ImageDraw.Draw(img)

    # Inner gold frame.
    inset = big * 0.055
    draw.rounded_rectangle(
        [inset, inset, big - inset, big - inset],
        radius=big * 0.19,
        outline=GOLD_DARK,
        width=int(big * 0.017),
    )
    draw.rounded_rectangle(
        [inset + big * 0.016, inset + big * 0.016, big - inset - big * 0.016, big - inset - big * 0.016],
        radius=big * 0.175,
        outline=GOLD,
        width=int(big * 0.009),
    )

    crown(draw, big * 0.5, big * 0.52, big * 0.60, big * 0.50)

    img = img.resize((size, size), Image.LANCZOS)
    img.putalpha(rounded_mask(size, int(size * 0.22)))
    return img


def build_foreground(size):
    big = size * SS
    img = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    crown(draw, big * 0.5, big * 0.52, big * 0.46, big * 0.38)
    return img.resize((size, size), Image.LANCZOS)


def build_background(size):
    big = size * SS
    img = gradient(big, EMERALD, EMERALD_DARK).convert("RGBA")
    draw = ImageDraw.Draw(img)
    draw.ellipse(
        [big * 0.2, big * 0.2, big * 0.8, big * 0.8],
        fill=(34, 92, 70, 255),
    )
    return img.resize((size, size), Image.LANCZOS)


def main():
    build_main(512).save("icon.png")
    build_main(192).save("icon_192.png")
    build_foreground(432).save("icon_adaptive_fg.png")
    build_background(432).save("icon_adaptive_bg.png")
    print("Wrote icon.png, icon_192.png, icon_adaptive_fg.png, icon_adaptive_bg.png")


if __name__ == "__main__":
    main()
