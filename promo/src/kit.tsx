import React from 'react';
import { AbsoluteFill, Easing, Img, interpolate, staticFile, useCurrentFrame } from 'remotion';
import { C, MONO, SANS } from './theme';
import { CAPTIONS, SHOTS } from './timeline';

export const clamp01 = (v: number) => (v < 0 ? 0 : v > 1 ? 1 : v);
export const lerp = (a: number, b: number, t: number) => a + (b - a) * t;
const bz = (a: number, b: number, c: number, d: number) => Easing.bezier(a, b, c, d);
// Те же кривые, что в demos/_fixtures/Polish.tsx (EASE) — параметры демо не «на глаз».
export const EASE = {
  snappy: bz(0.16, 1, 0.3, 1),
  out: bz(0.22, 1, 0.36, 1),
  smooth: bz(0.65, 0, 0.35, 1),
  swift: bz(0.4, 0, 0.2, 1),
  exit: bz(0.7, 0, 0.84, 0),
  overshoot: bz(0.34, 1.45, 0.64, 1),
  linear: (t: number) => clamp01(t),
};
export const ramp = (frame: number, start: number, dur: number, ease: (t: number) => number = EASE.snappy) =>
  ease(clamp01((frame - start) / Math.max(1e-6, dur)));
export const CL = { extrapolateLeft: 'clamp', extrapolateRight: 'clamp' } as const;

/** Статичное плёночное зерно (детерминированное, без мерцания). */
export const Grain: React.FC<{ opacity?: number; blend?: React.CSSProperties['mixBlendMode'] }> = ({
  opacity = 0.08,
  blend = 'overlay',
}) => (
  <AbsoluteFill style={{ pointerEvents: 'none', opacity, mixBlendMode: blend }}>
    <svg width="100%" height="100%">
      <filter id="grain">
        <feTurbulence type="fractalNoise" baseFrequency="0.85" numOctaves={3} seed={7} stitchTiles="stitch" />
        <feColorMatrix type="saturate" values="0" />
      </filter>
      <rect width="100%" height="100%" filter="url(#grain)" />
    </svg>
  </AbsoluteFill>
);

/** Ночная сцена приложения: тёмный фон, «лунное» свечение и зерно. */
export const NightStage: React.FC<{
  glow?: { x: number; y: number; r?: number; color?: string; a?: number };
  children?: React.ReactNode;
}> = ({ glow = { x: 0.6, y: 0.22 }, children }) => {
  const color = glow.color ?? '201,163,106';
  const a = glow.a ?? 0.22;
  return (
    <AbsoluteFill style={{ background: C.night }}>
      <AbsoluteFill
        style={{
          background: `radial-gradient(${glow.r ?? 900}px ${glow.r ?? 900}px at ${glow.x * 100}% ${glow.y * 100}%, rgba(${color},${a}) 0%, rgba(${color},${a * 0.25}) 45%, rgba(${color},0) 75%)`,
        }}
      />
      {children}
      <Grain />
    </AbsoluteFill>
  );
};

/** Телефон: рамка + снимок экрана приложения 1170×2532. */
export const Phone: React.FC<{ src: string; width: number; children?: React.ReactNode; shadow?: string }> = ({
  src,
  width,
  children,
  shadow,
}) => {
  const h = (width * 2532) / 1170;
  const bezel = Math.round(width * 0.032);
  const r = width * 0.13;
  return (
    <div
      style={{
        position: 'relative',
        width: width + bezel * 2,
        height: h + bezel * 2,
        borderRadius: r + bezel,
        padding: bezel,
        background: 'linear-gradient(160deg, #2a2830 0%, #0b0a0e 45%, #16151b 100%)',
        boxShadow: shadow ?? '0 0 0 1.5px rgba(255,255,255,0.09), 0 40px 90px rgba(0,0,0,0.55)',
      }}
    >
      <div style={{ position: 'relative', width, height: h, borderRadius: r, overflow: 'hidden', background: '#000' }}>
        <Img src={staticFile(src)} style={{ width: '100%', height: '100%', display: 'block' }} />
        {children}
        <div
          style={{
            position: 'absolute',
            top: width * 0.025,
            left: '50%',
            width: width * 0.27,
            height: width * 0.072,
            marginLeft: -width * 0.135,
            borderRadius: 999,
            background: '#050507',
          }}
        />
      </div>
    </div>
  );
};

/** Цифровой барабан (из demos/typography/paper-title-card DigitRoll): двойной ряд 0–9, 22f, stagger 4f. */
const DIGITS = '0123456789';
export const DigitRoll: React.FC<{ value: string; delay: number; size: number; color: string; font?: string }> = ({
  value,
  delay,
  size,
  color,
  font = MONO,
}) => {
  const frame = useCurrentFrame();
  const lineH = size * 1.15;
  return (
    <span style={{ display: 'inline-flex', overflow: 'hidden', height: lineH, verticalAlign: 'bottom' }}>
      {value.split('').map((ch, i) => {
        if (ch < '0' || ch > '9') {
          return (
            <span key={i} style={{ fontFamily: font, fontSize: size, lineHeight: `${lineH}px`, color }}>
              {ch}
            </span>
          );
        }
        const t = interpolate(frame, [delay + i * 4, delay + i * 4 + 22], [0, 1], {
          ...CL,
          easing: Easing.bezier(0.25, 0.8, 0.25, 1),
        });
        const offset = (10 + DIGITS.indexOf(ch)) * t * lineH;
        return (
          <span key={i} style={{ display: 'inline-block', height: lineH }}>
            <span style={{ display: 'block', transform: `translateY(${-offset}px)` }}>
              {(DIGITS + DIGITS).split('').map((d, j) => (
                <span
                  key={j}
                  style={{
                    display: 'block',
                    fontFamily: font,
                    fontSize: size,
                    lineHeight: `${lineH}px`,
                    color,
                    fontVariantNumeric: 'tabular-nums',
                  }}
                >
                  {d}
                </span>
              ))}
            </span>
          </span>
        );
      })}
    </span>
  );
};

/** Пробел после слова: короткие слова и предпоследнее слово фразы не отрываются от следующего. */
const sep = (word: string, beforeLast: boolean) => {
  const w = word.replace(/[«»,.:?!—]/g, '');
  return beforeLast || w.length <= 3 || word === '—' ? '\u00A0' : ' ';
};

/** Субтитры по словам: текущая фраза, произносимое слово — угольком. */
export const Captions: React.FC = () => {
  const frame = useCurrentFrame();
  const from = SHOTS.options.from;
  const to = SHOTS.summary.from + SHOTS.summary.dur;
  if (frame < from || frame >= to) return null;
  const idx = CAPTIONS.findIndex((p, i) => {
    const next = CAPTIONS[i + 1];
    return frame >= p.start - 3 && frame < (next ? next.start - 3 : p.end + 20);
  });
  if (idx < 0) return null;
  const p = CAPTIONS[idx];
  const t = ramp(frame, p.start - 3, 6, EASE.out);
  return (
    <AbsoluteFill style={{ justifyContent: 'flex-end', alignItems: 'center', paddingBottom: 290, pointerEvents: 'none' }}>
      <div
        style={{
          maxWidth: 820,
          textWrap: 'balance',
          padding: '16px 28px 18px',
          borderRadius: 26,
          background: 'rgba(13,12,16,0.72)',
          backdropFilter: 'blur(8px)',
          boxShadow: '0 0 0 1px rgba(255,255,255,0.06)',
          opacity: t,
          transform: `translateY(${(1 - t) * 10}px)`,
          textAlign: 'center',
          fontFamily: SANS,
          fontWeight: 700,
          fontSize: 58,
          lineHeight: 1.18,
          letterSpacing: '-0.01em',
        }}
      >
        {p.words.map((w, i) => {
          const active = frame >= w.start && frame < w.end + 4;
          const said = frame >= w.start;
          return (
            <span key={i} style={{ color: active ? C.ember : said ? C.moon : 'rgba(243,237,226,0.55)' }}>
              {w.text.replace(/[«»]/g, '').replace('-', '\u2011')}
              {i < p.words.length - 1 ? sep(p.words[i].text, i === p.words.length - 2) : ''}
            </span>
          );
        })}
      </div>
    </AbsoluteFill>
  );
};

export const monoKicker = (size = 26, color: string = C.mist): React.CSSProperties => ({
  fontFamily: MONO,
  fontSize: size,
  letterSpacing: '0.14em',
  textTransform: 'uppercase',
  color,
});
