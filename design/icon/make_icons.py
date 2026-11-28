"""Иконки «Дорогого сна» из исходника design/icon/source.png (будильник с луной и ₽ на ночном фоне).

1. Рисунок отделяется от фона, цвета приводятся к фирменным (латунь, уголёк), края остаются сглаженными.
2. Android 8+: адаптивная иконка — фон цветом, рисунок отдельным слоем внутри безопасного круга
   (иначе круглая маска срежет колокольчики), плюс монохромный слой для тематических иконок Android 13+.
3. Android 7 и веб: квадрат со скруглением; maskable-иконка для веба — рисунок в безопасной зоне 80%.
Запуск из корня репозитория: python3 design/icon/make_icons.py
"""

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
SRC = Path(__file__).with_name("source.png")
OUT = Path(__file__).parent
RES = ROOT / "android/app/src/main/res"
WEB = ROOT / "web"

NIGHT = np.array([0x0D, 0x0C, 0x10])
BRASS = np.array([0xE9, 0xC8, 0x8C])
EMBER = np.array([0xFF, 0x5A, 0x2C])


def extract() -> Image.Image:
    """Рисунок на прозрачном фоне: пиксель = a·цвет + (1−a)·фон → берём цвет-эталон и a."""
    a = np.asarray(Image.open(SRC).convert("RGB")).astype(float)
    bg = np.median(a[:40, :40].reshape(-1, 3), axis=0)
    src_brass = np.array([238.0, 198.0, 126.0])
    src_ember = np.array([253.0, 90.0, 41.0])
    d = a - bg
    best_alpha = np.zeros(a.shape[:2])
    best_resid = np.full(a.shape[:2], np.inf)
    color = np.zeros(a.shape)
    for src_c, out_c in ((src_brass, BRASS), (src_ember, EMBER)):
        v = src_c - bg
        alpha = np.clip((d @ v) / (v @ v), 0, 1)
        resid = np.linalg.norm(d - alpha[..., None] * v, axis=2)
        better = resid < best_resid
        best_resid = np.where(better, resid, best_resid)
        best_alpha = np.where(better, alpha, best_alpha)
        color[better] = out_c
    best_alpha[best_alpha < 0.04] = 0  # шум фона
    rgba = np.dstack([color, best_alpha * 255]).astype(np.uint8)
    img = Image.fromarray(rgba, "RGBA")
    return img.crop(img.getbbox())


def place(art: Image.Image, size: int, radius_frac: float) -> Image.Image:
    """Рисунок по центру холста size×size так, чтобы самая дальняя точка была в radius_frac·size от центра."""
    arr = np.asarray(art)[..., 3]
    ys, xs = np.nonzero(arr > 8)
    cx, cy = art.width / 2, art.height / 2
    r = np.sqrt((xs - cx) ** 2 + (ys - cy) ** 2).max()
    scale = radius_frac * size / r
    w, h = max(1, round(art.width * scale)), max(1, round(art.height * scale))
    small = art.resize((w, h), Image.LANCZOS)
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    canvas.alpha_composite(small, ((size - w) // 2, (size - h) // 2))
    return canvas


def on_background(fg: Image.Image, rounded: bool) -> Image.Image:
    size = fg.width
    bg = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    color = tuple(int(c) for c in NIGHT) + (255,)
    if rounded:
        ImageDraw.Draw(bg).rounded_rectangle([0, 0, size - 1, size - 1], radius=round(size * 0.22), fill=color)
    else:
        bg.paste(color, (0, 0, size, size))
    bg.alpha_composite(fg)
    return bg


def monochrome(fg: Image.Image) -> Image.Image:
    a = np.asarray(fg)[..., 3]
    return Image.fromarray(np.dstack([np.full_like(a, 255)] * 3 + [a]), "RGBA")


def main() -> None:
    art = extract()
    # Мастер-файлы
    place(art, 1024, 0.42).save(OUT / "icon-art-1024.png")
    on_background(place(art, 1024, 0.40), rounded=False).convert("RGB").save(OUT / "icon-1024.png")

    densities = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}
    for name, k in densities.items():
        d = RES / f"mipmap-{name}"
        d.mkdir(parents=True, exist_ok=True)
        # Адаптивная: холст 108dp, безопасный круг 66dp в диаметре → радиус рисунка 0.30 холста
        fg = place(art, round(108 * k), 0.30)
        fg.save(d / "ic_launcher_foreground.png")
        monochrome(fg).save(d / "ic_launcher_monochrome.png")
        # Обычная (Android 7): 48dp, квадрат со скруглением
        on_background(place(art, round(48 * k), 0.40), rounded=True).save(d / "ic_launcher.png")

    anydpi = RES / "mipmap-anydpi-v26"
    anydpi.mkdir(exist_ok=True)
    (anydpi / "ic_launcher.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@color/ic_launcher_background"/>\n'
        '    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>\n'
        '    <monochrome android:drawable="@mipmap/ic_launcher_monochrome"/>\n'
        "</adaptive-icon>\n"
    )

    for s in (192, 512):
        on_background(place(art, s, 0.40), rounded=True).save(WEB / "icons" / f"Icon-{s}.png")
        # maskable: браузер сам режет форму, рисунок — в безопасном круге 80%
        on_background(place(art, s, 0.34), rounded=False).save(WEB / "icons" / f"Icon-maskable-{s}.png")
    on_background(place(art, 32, 0.44), rounded=True).save(WEB / "favicon.png")
    print("ok")


if __name__ == "__main__":
    main()
