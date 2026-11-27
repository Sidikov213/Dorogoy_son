"""Готовит текстуры для видео из снимков экранов (public/tex/*.png, их делает capture.cjs):
qr-card.png, receipt.png, summary-page.png, icon.png и layout.json (строки чека, кнопки, блоки «Итогов»).
Запуск: python3 tools/prepare_textures.py  (из папки promo)."""
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
TEX = ROOT / 'public' / 'tex'
PAPER = np.array([0xEF, 0xE6, 0xD6])
EMBER = np.array([0xFF, 0x5A, 0x2C])


def rgb(name):
    return np.asarray(Image.open(TEX / name).convert('RGB')).astype(int)


def bands(gray, thr=110, minpix=6):
    ink = (gray < thr).sum(axis=1)
    out, start = [], None
    for y, v in enumerate(ink):
        if v >= minpix and start is None:
            start = y
        if v < minpix and start is not None:
            if y - start >= 6:
                out.append([start, y])
            start = None
    merged = []
    for b in out:
        if merged and b[0] - merged[-1][1] < 10:
            merged[-1][1] = b[1]
        else:
            merged.append(b)
    return merged


def bbox(mask):
    ys, xs = np.where(mask)
    return [int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1]


def main():
    lay = {}
    # QR-карточка из настроек: бумажный прямоугольник в верхней части экрана
    s = rgb('settings.png')[:2100]
    m = np.abs(s - PAPER).sum(axis=2) < 40
    rows = np.where(m.sum(axis=1) > s.shape[1] * 0.25)[0]
    cols = np.where(m.sum(axis=0) > rows.size * 0.3)[0]
    box = (int(cols.min()), int(rows.min()), int(cols.max()) + 1, int(rows.max()) + 1)
    card = Image.open(TEX / 'settings.png').crop(box).convert('RGBA')
    a = np.asarray(card).copy()
    lum = a[..., :3].mean(axis=2)
    a[:, :, 3] = np.where(lum < 90, 0, 255).astype(np.uint8)  # зубцы на тёмном фоне → прозрачно
    a[24:-24, :, 3] = 255  # внутри — QR и текст, не трогаем
    Image.fromarray(a).save(TEX / 'qr-card.png')
    lay['qrCard'] = {'w': card.width, 'h': card.height}

    # Чек после «Ещё 10 минут»: строки, где бумага занимает больше половины ширины
    p = rgb('paid.png')
    x0, x1 = 96, 1074
    frac = (np.abs(p - PAPER).sum(axis=2) < 40)[:, x0:x1].mean(axis=1)
    r = np.where(frac > 0.5)[0]
    r = r[r < 1600]
    top, bot = int(r.min()), int(r.max()) + 1 + 18
    rec = Image.open(TEX / 'paid.png').crop((x0, top, x1, bot)).convert('RGBA')
    a = np.asarray(rec).copy()
    lum = a[..., :3].mean(axis=2)
    a[:, :, 3] = 255
    a[-30:, :, 3] = np.where(lum[-30:] < 90, 0, 255)
    Image.fromarray(a).save(TEX / 'receipt.png')
    gray = np.asarray(Image.open(TEX / 'paid.png').convert('L').crop((x0, top, x1, bot))).astype(int)
    lay['receipt'] = {'w': rec.width, 'h': rec.height, 'bands': [b for b in bands(gray) if b[0] > 20]}

    # Экран звонка: кнопки (замерено по снимку 1170×2532)
    lay['ring'] = {'wake': [66, 1650, 1104, 1866], 'snooze': [66, 1902, 1104, 2106], 'dismiss': [66, 2136, 1104, 2340]}

    # «Итоги»: страница целиком, «350 ₽» и карточка приюта
    Image.open(TEX / 'summary.png').crop((0, 0, 1170, 1445 * 3)).save(TEX / 'summary-page.png')
    sm = rgb('summary-page.png')
    brass = (np.abs(sm - np.array([0xE9, 0xC8, 0x8C])).sum(axis=2) < 45) | (
        np.abs(sm - np.array([0xC9, 0xA3, 0x6A])).sum(axis=2) < 45
    )
    rr = np.where(brass.sum(axis=1) > 600)[0]
    cc = np.where(brass[rr.min() : rr.max()].sum(axis=0) > 50)[0]
    lay['summary'] = {
        'w': 1170,
        'h': 1445 * 3,
        'num350': bbox(np.abs(sm[:900] - EMBER).sum(axis=2) < 70),
        'shelter': [int(cc.min()), int(rr.min()), int(cc.max()) + 1, int(rr.max()) + 1],
    }
    (TEX / 'layout.json').write_text(json.dumps(lay, indent=1))
    (ROOT / 'src' / 'layout.json').write_text(json.dumps(lay, indent=1))
    make_icon(1024).save(TEX / 'icon.png')
    print('ok', {k: (v if k != 'receipt' else len(v['bands'])) for k, v in lay.items()})


def make_icon(size):
    """Иконка приложения: полумесяц-монета с ₽ (как в Android-сборке)."""
    S = size * 4
    img = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([0, 0, S - 1, S - 1], radius=int(S * 0.23), fill=(13, 12, 16, 255))
    glow = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    r, cx, cy = S * 0.30, S * 0.5, S * 0.47
    ImageDraw.Draw(glow).ellipse([cx - r * 1.25, cy - r * 1.25, cx + r * 1.25, cy + r * 1.25], fill=(201, 163, 106, 70))
    img = Image.alpha_composite(img, glow.filter(ImageFilter.GaussianBlur(S * 0.06)))
    moon = Image.new('L', (S, S), 0)
    mm = ImageDraw.Draw(moon)
    mm.ellipse([cx - r, cy - r, cx + r, cy + r], fill=255)
    off = r * 0.42
    mm.ellipse([cx - r + off, cy - r - off * 0.55, cx + r + off, cy + r - off * 0.55], fill=0)
    img.paste(Image.new('RGBA', (S, S), (233, 200, 140, 255)), (0, 0), moon)
    font = ImageFont.truetype(str(ROOT / 'public' / 'fonts' / 'CormorantGaramond-SemiBoldItalic.ttf'), int(S * 0.40))
    ImageDraw.Draw(img).text((cx + r * 0.38, cy + r * 0.08), '₽', font=font, fill=(255, 90, 44, 255), anchor='mm')
    return img.resize((size, size), Image.LANCZOS)


if __name__ == '__main__':
    main()
