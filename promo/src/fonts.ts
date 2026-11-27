// Шрифты приложения «Дорогой сон»: Cormorant (время, заголовки), Manrope (интерфейс), JetBrains Mono (деньги, чеки).
// Два пути одновременно: CSS @font-face (браузер грузит сам) и FontFace API с явным ожиданием.
// Загрузка последовательная, у каждого файла тайм-аут и повтор: зависший запрос не держит рендер вечно.
import { useEffect, useState } from 'react';
import { continueRender, delayRender, staticFile } from 'remotion';

const FILES: [string, string, string, string][] = [
  ['Cormorant', 'CormorantGaramond-Medium.ttf', '500', 'normal'],
  ['Cormorant', 'CormorantGaramond-SemiBold.ttf', '600', 'normal'],
  ['Cormorant', 'CormorantGaramond-MediumItalic.ttf', '500', 'italic'],
  ['Cormorant', 'CormorantGaramond-SemiBoldItalic.ttf', '600', 'italic'],
  ['JetBrainsMono', 'JetBrainsMono-Regular.ttf', '400', 'normal'],
  ['JetBrainsMono', 'JetBrainsMono-SemiBold.ttf', '600', 'normal'],
  ['Manrope', 'Manrope-Regular.ttf', '400', 'normal'],
  ['Manrope', 'Manrope-Medium.ttf', '500', 'normal'],
  ['Manrope', 'Manrope-SemiBold.ttf', '600', 'normal'],
  ['Manrope', 'Manrope-Bold.ttf', '700', 'normal'],
  ['Manrope', 'Manrope-ExtraBold.ttf', '800', 'normal'],
];

const withTimeout = <T,>(p: Promise<T>, ms: number) =>
  Promise.race([p, new Promise<never>((_, rej) => setTimeout(() => rej(new Error('timeout')), ms))]);

const loadOne = async ([family, file, weight, style]: (typeof FILES)[number]) => {
  for (let attempt = 0; attempt < 3; attempt++) {
    try {
      const face = new FontFace(family, `url(${staticFile(`fonts/${file}`)})`, { weight, style });
      await withTimeout(face.load(), 6000);
      document.fonts.add(face);
      return;
    } catch (e) {
      console.warn(`font ${file} attempt ${attempt + 1} failed`, e);
    }
  }
};

let fontsPromise: Promise<void> | null = null;

/** Загрузить шрифты один раз на вкладку. */
export const loadFonts = () => {
  if (fontsPromise) return fontsPromise;
  if (typeof document === 'undefined') return (fontsPromise = Promise.resolve());
  const css = FILES.map(
    ([family, file, weight, style]) =>
      `@font-face{font-family:'${family}';src:url('${staticFile(`fonts/${file}`)}') format('truetype');font-weight:${weight};font-style:${style};font-display:block;}`,
  ).join('\n');
  const tag = document.createElement('style');
  tag.textContent = css;
  document.head.appendChild(tag);
  fontsPromise = (async () => {
    for (const f of FILES) await loadOne(f);
    await withTimeout(document.fonts.ready, 5000).catch(() => undefined);
  })();
  return fontsPromise;
};

/** Ожидание шрифтов внутри компонента: delayRender создаётся, когда Remotion уже готов его учитывать. */
export const useFonts = () => {
  const [handle] = useState(() => delayRender('fonts', { timeoutInMilliseconds: 90000 }));
  useEffect(() => {
    let alive = true;
    loadFonts().finally(() => {
      if (alive) continueRender(handle);
    });
    return () => {
      alive = false;
      continueRender(handle);
    };
  }, [handle]);
};
