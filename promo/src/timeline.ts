// Единственный источник правды по времени. Озвучка — дубль B (ElevenLabs, голос Fil),
// тайминги слов из расшифровки eleven_scribe_v1. Границы сцен стоят в паузах между фразами.
import words from '../vo/words-take-b.json';

export const FPS = 30;
export const WIDTH = 1080;
export const HEIGHT = 1920;
export const f = (s: number) => Math.round(s * FPS);

export type Word = { text: string; start: number; end: number; s: number };
export const WORDS: Word[] = (words as [string, number, number][])
  .filter(([t]) => !t.startsWith('['))
  .map(([text, start, end]) => ({ text, start: f(start), end: f(end), s: start }));

/** Кадр начала первого слова, начинающегося с prefix (после кадра after). */
export const cue = (prefix: string, after = 0) => {
  const w = WORDS.find((x) => x.start >= after && x.text.replace(/[«»]/g, '').startsWith(prefix));
  if (!w) throw new Error(`cue not found: ${prefix}`);
  return w.start;
};

export const SHOTS = {
  hook: { from: 0, dur: 122 }, // «Ещё пять минут…» Знакомо?
  brand: { from: 122, dur: 140 }, // Это «Дорогой сон» — будильник…
  options: { from: 262, dur: 222 }, // Утром — три варианта…
  scan: { from: 484, dur: 156 }, // Хочешь бесплатно? … QR … 20 шагов
  receipt: { from: 640, dur: 152 }, // Проспал — держи чек. 70% …
  summary: { from: 792, dur: 140 }, // А в конце месяца — итоги…
  outro: { from: 932, dur: 148 }, // «Дорогой сон». Проспал — покормил собаку.
} as const;
export const TOTAL = SHOTS.outro.from + SHOTS.outro.dur; // 1080f = 36 с

// Субтитры: фразы как отрезки озвучки (сцены 3–6; в 1–2 и 7 слова и так крупно на экране).
const phrase = (fromS: number, toS: number, text?: string) => {
  const ws = WORDS.filter((w) => w.s >= fromS && w.s <= toS);
  return { words: ws, text, start: ws[0].start, end: ws[ws.length - 1].end };
};
export const CAPTIONS = [
  phrase(8.7, 10.25),
  phrase(10.3, 11.8),
  phrase(11.8, 13.9),
  phrase(14.0, 16.0),
  phrase(16.2, 17.25),
  phrase(17.3, 19.8),
  phrase(19.8, 21.3),
  phrase(21.4, 23.2),
  phrase(23.25, 26.42),
  phrase(26.43, 28.4),
  phrase(28.45, 30.95),
];
