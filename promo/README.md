# Промо-ролик «Дорогой сон»

Вертикальное видео 1080×1920, 36 с, 30 fps, русская озвучка. Сделано на [Remotion](https://www.remotion.dev/) по методике [video-shotcraft](https://github.com/Vincentwei1021/video-shotcraft): кадры взяты из её карт `paper-title-card`, `brand-ink-open`, `spotlight-hero-card`, `scan-bracket-sweep`, `document-typewriter-reveal` и `logo-shrink-wordmark-lockup`.

Готовые файлы:
- `video/dorogoy-son-promo.mp4` — голос, музыка, эффекты, субтитры;
- `video/dorogoy-son-promo-nobgm.mp4` — то же без музыки, чтобы подложить свой трек в Reels или TikTok.

## Что внутри

| Путь | Что это |
|---|---|
| `SPEC.md` | бриф, решения, раскадровка по кадрам, правки после проверки |
| `REVIEW-v1.md` | отчёт независимой проверки первой версии (всё обязательное исправлено в v2) |
| `src/timeline.ts` | границы сцен и субтитры — единственный источник времени |
| `src/scenes/*.tsx` | семь сцен |
| `src/sfx.ts` | таблица звуковых эффектов, привязанных к сценам и словам |
| `vo/take-b.mp3`, `vo/words-take-b.json` | озвучка ElevenLabs (голос Fil, eleven_v4) и тайминги слов |
| `public/tex/` | снимки экранов приложения в 3x и подготовленные из них текстуры |
| `public/audio/CREDITS.md` | откуда звук, лицензии, хэши |

## Пересобрать видео

```bash
cd promo
npm ci
vo/prepare.sh vo/take-b.mp3          # нормализует голос → public/audio/vo.mp3
npx remotion render src/index.ts DorogoySonPromo out/promo.mp4 \
  --props=props-final.json --crf=15 --x264-preset=slow --color-space=bt709 --jpeg-quality=95
npx remotion render src/index.ts DorogoySonPromo out/promo-nobgm.mp4 --props=props-nobgm.json \
  --crf=15 --x264-preset=slow --color-space=bt709 --jpeg-quality=95
```

Нужен Chrome: Remotion скачает его сам, или укажите свой через `--browser-executable`. Посмотреть и поправить в браузере: `npx remotion studio src/index.ts`.

## Если поменялись экраны приложения

1. В корне репозитория: `flutter build web --no-web-resources-cdn`, затем раздать `build/web` на порту 8765 (например, `python3 -m http.server 8765`).
2. `node tools/capture.cjs` — снимки сцен `?preview=…` в `public/tex/` (нужен Playwright).
3. `python3 tools/prepare_textures.py` — вырезает QR-карточку, чек и страницу «Итогов», находит строки чека и блоки, пишет `layout.json`.

Новый текст озвучки потребует новой генерации в ElevenLabs и новых таймингов слов: границы сцен в `src/timeline.ts` стоят в паузах между фразами.

`sfx.py` пересоздаёт синтезированные эффекты в `public/audio/sfx/` (запуск из папки `promo`).
