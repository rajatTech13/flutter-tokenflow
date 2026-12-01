"""TokenFlow app icon generator.
Run:  python3 make_icon.py
Outputs: icon_1024.png, icon_foreground.png, icon_monochrome.png, icon_preview.png
Requires: pillow, numpy
"""
import math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

S = 1024          # output size
SS = 2            # supersampling factor (smoother edges)
N = S * SS


def hexc(h):
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))


VIOLET = hexc('#6C5CE7')
CYAN = hexc('#00C2FF')
NAVY1 = hexc('#0B1020')
NAVY2 = hexc('#1C2354')


def lin_grad(c1, c2, angle_deg=45):
    ys, xs = np.mgrid[0:N, 0:N].astype(np.float32)
    a = math.radians(angle_deg)
    d = xs * math.cos(a) + ys * math.sin(a)
    t = (d - d.min()) / (d.max() - d.min())
    arr = np.zeros((N, N, 4), np.uint8)
    for i in range(3):
        arr[..., i] = (c1[i] + (c2[i] - c1[i]) * t).astype(np.uint8)
    arr[..., 3] = 255
    return Image.fromarray(arr, 'RGBA')


def sweep_grad(cx, cy, start_deg, sweep_deg, c1, c2):
    ys, xs = np.mgrid[0:N, 0:N].astype(np.float32)
    deg = np.degrees(np.arctan2(ys - cy, xs - cx))
    t = np.clip((((deg - start_deg + 25) % 360) - 25) / sweep_deg, 0, 1)  # -25: start cap stays violet
    arr = np.zeros((N, N, 4), np.uint8)
    for i in range(3):
        arr[..., i] = (c1[i] + (c2[i] - c1[i]) * t).astype(np.uint8)
    arr[..., 3] = 255
    return Image.fromarray(arr, 'RGBA')


def bez(p0, p1, p2, p3, n=48):
    pts = []
    for i in range(n + 1):
        t = i / n
        x = (1-t)**3*p0[0] + 3*(1-t)**2*t*p1[0] + 3*(1-t)*t**2*p2[0] + t**3*p3[0]
        y = (1-t)**3*p0[1] + 3*(1-t)**2*t*p1[1] + 3*(1-t)*t**2*p2[1] + t**3*p3[1]
        pts.append((x, y))
    return pts


def shield_points():
    dy = -8
    pts = [(512, 372), (642, 420), (642, 520)]
    pts += bez((642, 520), (642, 600), (585, 648), (512, 672))
    pts += bez((512, 672), (439, 648), (382, 600), (382, 520))[1:]
    pts += [(382, 420)]
    return [(x, y + dy) for x, y in pts]


CHECK = [(450, 506), (495, 552), (578, 456)]


def build_masks(scale):
    """Return dict of L-mode masks (ring, shield, check, dot) at N x N."""
    c = 512

    def P(x, y):
        return ((c + (x - c) * scale) * SS, (c + (y - c) * scale) * SS)

    cx, cy = P(512, 512)
    R = 300 * scale * SS
    W = 64 * scale * SS
    outer = R + W / 2

    # ring (270 degree sweep, round caps)
    ring = Image.new('L', (N, N), 0)
    d = ImageDraw.Draw(ring)
    d.arc((cx - outer, cy - outer, cx + outer, cy + outer), -90, 180, fill=255, width=int(W))
    for ax, ay in [(cx, cy - R), (cx - R, cy)]:
        d.ellipse((ax - W/2, ay - W/2, ax + W/2, ay + W/2), fill=255)

    # track (full faint circle)
    track = Image.new('L', (N, N), 0)
    ImageDraw.Draw(track).ellipse(
        (cx - outer, cy - outer, cx + outer, cy + outer), outline=255, width=int(W))

    # shield with softened corners
    pts = [P(x, y) for x, y in shield_points()]
    shield = Image.new('L', (N, N), 0)
    d = ImageDraw.Draw(shield)
    d.polygon(pts, fill=255)
    d.line(pts + [pts[0], pts[1]], fill=255, width=int(24 * scale * SS), joint='curve')

    # check mark
    cpts = [P(x, y) for x, y in CHECK]
    check = Image.new('L', (N, N), 0)
    d = ImageDraw.Draw(check)
    cw = 40 * scale * SS
    d.line(cpts, fill=255, width=int(cw), joint='curve')
    for x, y in cpts:
        d.ellipse((x - cw/2, y - cw/2, x + cw/2, y + cw/2), fill=255)

    # end handle dot
    dot = Image.new('L', (N, N), 0)
    ex, ey = cx - R, cy
    r = 19 * scale * SS
    ImageDraw.Draw(dot).ellipse((ex - r, ey - r, ex + r, ey + r), fill=255)

    return dict(ring=ring, track=track, shield=shield, check=check, dot=dot, cx=cx, cy=cy)


def colored(mask, color, alpha=255):
    layer = Image.new('RGBA', (N, N), color + (alpha,))
    layer.putalpha(mask.point(lambda v: v * alpha // 255))
    return layer


def color_layer(scale):
    m = build_masks(scale)
    out = Image.new('RGBA', (N, N), (0, 0, 0, 0))

    # glow behind ring
    glow_mask = m['ring'].filter(ImageFilter.GaussianBlur(26 * SS))
    glow = sweep_grad(m['cx'], m['cy'], -90, 270, VIOLET, CYAN)
    glow.putalpha(glow_mask.point(lambda v: int(v * 0.75)))
    out = Image.alpha_composite(out, glow)

    # faint track
    out = Image.alpha_composite(out, colored(m['track'], (255, 255, 255), 24))

    # gradient ring
    ring = sweep_grad(m['cx'], m['cy'], -90, 270, VIOLET, CYAN)
    ring.putalpha(m['ring'])
    out = Image.alpha_composite(out, ring)

    # shield glow + gradient shield
    sg = m['shield'].filter(ImageFilter.GaussianBlur(18 * SS))
    sglow = lin_grad(VIOLET, CYAN, 45)
    sglow.putalpha(sg.point(lambda v: int(v * 0.45)))
    out = Image.alpha_composite(out, sglow)
    shield = lin_grad(VIOLET, CYAN, 55)
    shield.putalpha(m['shield'])
    out = Image.alpha_composite(out, shield)

    # white check
    out = Image.alpha_composite(out, colored(m['check'], (255, 255, 255)))

    # handle dot with glow
    dg = m['dot'].filter(ImageFilter.GaussianBlur(12 * SS))
    out = Image.alpha_composite(out, colored(dg, (255, 255, 255), 200))
    out = Image.alpha_composite(out, colored(m['dot'], (255, 255, 255)))
    return out


def background():
    bg = lin_grad(NAVY1, NAVY2, 55)
    glow = Image.new('L', (N, N), 0)
    r = 470 * SS
    ImageDraw.Draw(glow).ellipse((N/2 - r, N/2 - r, N/2 + r, N/2 + r), fill=255)
    glow = glow.filter(ImageFilter.GaussianBlur(170 * SS))
    g = Image.new('RGBA', (N, N), VIOLET + (255,))
    g.putalpha(glow.point(lambda v: int(v * 0.30)))
    return Image.alpha_composite(bg, g)


def mono_layer(scale):
    m = build_masks(scale)
    shape = Image.new('L', (N, N), 0)
    shape.paste(255, mask=m['ring'])
    shape.paste(255, mask=m['shield'])
    shape.paste(255, mask=m['dot'])
    # cut the check out of the shield
    shape.paste(0, mask=m['check'])
    out = Image.new('RGBA', (N, N), (255, 255, 255, 0))
    out.putalpha(shape)
    return out


def down(img):
    return img.resize((S, S), Image.LANCZOS)


def squircle(img, size):
    img = img.resize((size, size), Image.LANCZOS).convert('RGBA')
    mask = Image.new('L', (size * 4, size * 4), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, size * 4 - 1, size * 4 - 1), radius=int(size * 4 * 0.2237), fill=255)
    mask = mask.resize((size, size), Image.LANCZOS)
    img.putalpha(mask)
    return img


if __name__ == '__main__':
    bg = background()

    full = Image.alpha_composite(bg, color_layer(1.0))
    full_small = down(full).convert('RGB')          # iOS / legacy: no alpha
    full_small.save('icon_1024.png')

    down(color_layer(0.80)).save('icon_foreground.png')   # Android adaptive (safe zone)
    down(mono_layer(0.80)).save('icon_monochrome.png')    # Android 13 themed icon

    # preview sheet
    W, H = 1500, 640
    sheet = Image.new('RGBA', (W, H), (233, 236, 245, 255))
    x = 60
    for size in (400, 220, 120, 64, 40):
        ic = squircle(full_small, size)
        sheet.paste(ic, (x, (H - size) // 2), ic)
        x += size + 50
    sheet.convert('RGB').save('icon_preview.png')
    print('done')
