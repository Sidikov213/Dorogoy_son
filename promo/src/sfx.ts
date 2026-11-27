// Центральная таблица эффектов: каждый привязан к сцене через SHOTS + смещение, без «голых» кадров.
// Звуки синтезированы локально (sfx.py) — Freesound недоступен из этой среды; alarm-app.wav — звонок самого приложения.
import { SHOTS, cue } from './timeline';

type Sfx = { from: number; src: string; volume: number; dur?: number };
const o = SHOTS.options.from;
const s = SHOTS.scan.from;
const r = SHOTS.receipt.from;
const m = SHOTS.summary.from;
const e = SHOTS.outro.from;
const steps = cue('пройди');

export const SFX: Sfx[] = [
  { from: 0, src: 'alarm-app.wav', volume: 0.22, dur: 40 }, // звонок будильника под вздох
  { from: SHOTS.brand.from, src: 'whoosh.wav', volume: 0.35, dur: 27 }, // восход бумаги
  { from: o + 2, src: 'lamp-clunk.wav', volume: 0.28, dur: 18 }, // «推闸» лампы
  { from: o + 42, src: 'whoosh.wav', volume: 0.4, dur: 27 }, // телефон всплывает
  { from: o + 54, src: 'sparkle.wav', volume: 0.3, dur: 27 }, // контурный луч
  { from: o + 190, src: 'snap.wav', volume: 0.4, dur: 8 }, // посадка
  { from: s + 26, src: 'scan-hum.wav', volume: 0.18, dur: 120 }, // проходы скана
  ...Array.from({ length: 10 }, (_, k) => ({ from: steps + Math.round(k * 2.6), src: 'step.wav', volume: 0.35 - k * 0.015, dur: 4 })),
  { from: r + 8, src: 'printer.wav', volume: 0.32, dur: 45 }, // печать чека
  { from: m + 86, src: 'whoosh.wav', volume: 0.3, dur: 27 }, // скольжение к приюту
  { from: e + 20, src: 'impact.wav', volume: 0.16, dur: 42 }, // иконка встала
  { from: Math.max(cue('Проспал', cue('Дорогой', 900)), e + 46), src: 'sparkle.wav', volume: 0.22, dur: 27 }, // слоган
];
