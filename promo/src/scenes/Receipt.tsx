// Сцена 5 · document-typewriter-reveal: настоящий чек из приложения висит в тёмном зале с угольной
// подсветкой сзади и «пишется» сам — строки парами (cue = 8 + g·4.4, 9f на строку), маска цвета бумаги
// уезжает слева направо, угольная каретка только у самой свежей строки. Камера: косой крупный план
// шапки (zoom 1.42, rotY −18°, rotX 8°) → весь чек к ~64f → подъём, освобождая низ под слоган.
// Строка «приюту, 70%» получает угольную подложку (multiply) — когда голос говорит «70%».
import React from 'react';
import { AbsoluteFill, Easing, Img, interpolate, staticFile, useCurrentFrame } from 'remotion';
import { CL, EASE, NightStage, ramp } from '../kit';
import { C, EMBER_RGB, MONO, SERIF } from '../theme';
import { SHOTS, cue } from '../timeline';
import layout from '../layout.json';

const T0 = SHOTS.receipt.from;
const R = layout.receipt;
const S = 0.6;
const RW = R.w * S; // ≈ 587
const RH = R.h * S; // ≈ 800
const BANDS = R.bands as number[][];
const SHELTER_ROW = 6; // «приюту, 70%»
const HL_AT = cue('70%') - T0;
const TAG_AT = HL_AT + 8;
const WIPE = Easing.bezier(0.4, 0, 0.6, 1);

// Ключи камеры (монотонная интерполяция между ними, как в демо)
const KEYS = [
  { f: 0, zoom: 1.42, rotY: -18, rotX: 8, ty: 300 },
  { f: 26, zoom: 1.2, rotY: -10, rotX: 6, ty: 150 },
  { f: 60, zoom: 1.0, rotY: -4, rotX: 3, ty: 0 },
  { f: 90, zoom: 0.94, rotY: -3, rotX: 3, ty: -70 },
  { f: 152, zoom: 0.955, rotY: -3, rotX: 3, ty: -74 },
];
// Одна общая кривая времени + Catmull-Rom через ключи: скорость меняется плавно, без остановок на ключах.
const catmull = (p0: number, p1: number, p2: number, p3: number, t: number) =>
  0.5 * (2 * p1 + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (-p0 + 3 * p1 - 3 * p2 + p3) * t * t * t);
const cam = (frame: number) => {
  const tt = interpolate(frame, [0, 152], [0, 152], { ...CL, easing: EASE.swift });
  let i = 0;
  while (i < KEYS.length - 2 && tt > KEYS[i + 1].f) i++;
  const a = KEYS[Math.max(0, i - 1)], b = KEYS[i], c = KEYS[i + 1], d = KEYS[Math.min(KEYS.length - 1, i + 2)];
  const t = Math.min(1, Math.max(0, (tt - b.f) / (c.f - b.f)));
  const pick = (k: 'zoom' | 'rotY' | 'rotX' | 'ty') => catmull(a[k], b[k], c[k], d[k], t);
  return { zoom: pick('zoom'), rotY: pick('rotY'), rotX: pick('rotX'), ty: pick('ty') };
};

export const Receipt: React.FC = () => {
  const frame = useCurrentFrame();
  const c = cam(frame);
  // Пары строк: какая строка сейчас «пишется» (для каретки)
  const cues = BANDS.map((_, i) => 8 + Math.floor(i / 2) * 4.4 + (i % 2) * 1.5);
  const latest = cues.reduce((acc, q, i) => (frame >= q ? i : acc), -1);
  const hl = ramp(frame, HL_AT, 10, EASE.swift);
  const tag = ramp(frame, TAG_AT, 14, EASE.out);
  const idleBlink = frame < 8 && Math.floor(frame / 3) % 2 === 0;
  return (
    <NightStage glow={{ x: 0.5, y: 0.4, r: 900, color: EMBER_RGB, a: 0.16 }}>
      <AbsoluteFill style={{ perspective: 1600, perspectiveOrigin: '540px 800px' }}>
        <div
          style={{
            position: 'absolute',
            left: (1080 - RW) / 2,
            top: 440,
            width: RW,
            height: RH,
            transformOrigin: '50% 12%',
            transform: `translateY(${c.ty}px) rotateY(${c.rotY}deg) rotateX(${c.rotX}deg) scale(${c.zoom})`,
            transformStyle: 'preserve-3d',
          }}
        >
          {/* Подсветка за чеком */}
          <div
            style={{
              position: 'absolute',
              inset: -120,
              transform: 'translateZ(-40px)',
              background: `radial-gradient(closest-side, rgba(${EMBER_RGB},0.38), rgba(${EMBER_RGB},0.1) 55%, rgba(${EMBER_RGB},0) 100%)`,
              filter: 'blur(20px)',
            }}
          />
          <div style={{ position: 'absolute', inset: 0, filter: 'drop-shadow(0 50px 70px rgba(0,0,0,0.6))' }}>
            <Img src={staticFile('tex/receipt.png')} style={{ width: '100%', height: '100%', display: 'block' }} />
            {/* Подложка «приюту, 70%» */}
            {(() => {
              const [y0, y1] = BANDS[SHELTER_ROW];
              return (
                <div
                  style={{
                    position: 'absolute',
                    left: 34 * S,
                    width: `${hl * (R.w - 68) * S}px`,
                    top: (y0 - 10) * S,
                    height: (y1 - y0 + 20) * S,
                    background: `rgba(${EMBER_RGB},0.42)`,
                    mixBlendMode: 'multiply',
                    borderRadius: 6,
                  }}
                />
              );
            })()}
            {/* Маски «ещё не напечатано» */}
            {BANDS.map(([y0, y1], i) => {
              const p = interpolate(frame, [cues[i], cues[i] + 9], [1, 0], { ...CL, easing: WIPE });
              if (p <= 0) return null;
              const top = (y0 - 8) * S;
              const h = (y1 - y0 + 16) * S;
              const showCaret = i === latest && frame <= cues[i] + 11;
              return (
                <React.Fragment key={i}>
                  <div style={{ position: 'absolute', right: 0, top, height: h, width: `${p * 100}%`, background: C.paper }} />
                  {showCaret ? (
                    <div
                      style={{
                        position: 'absolute',
                        left: `${(1 - p) * 100}%`,
                        top,
                        height: h,
                        width: 3,
                        background: C.emberDeep,
                        boxShadow: `0 0 8px rgba(${EMBER_RGB},0.7)`,
                      }}
                    />
                  ) : null}
                </React.Fragment>
              );
            })}
            {idleBlink ? (
              <div style={{ position: 'absolute', left: 30 * S, top: (BANDS[0][0] - 8) * S, width: 3, height: 34, background: C.emberDeep }} />
            ) : null}
          </div>
        </div>
      </AbsoluteFill>
      {/* Слоган под чеком: две части, вторая — угольком */}
      <div
        style={{
          position: 'absolute',
          left: 0,
          right: 0,
          top: 1250,
          textAlign: 'center',
          opacity: tag,
          transform: `translateY(${(1 - tag) * 18}px)`,
          fontFamily: SERIF,
          fontStyle: 'italic',
          fontWeight: 600,
          fontSize: 92,
          lineHeight: 1,
          letterSpacing: '-0.02em',
          color: C.moon,
        }}
      >
        70% — <span style={{ color: C.ember }}>приюту</span>
        <div style={{ fontFamily: MONO, fontStyle: 'normal', fontWeight: 400, fontSize: 32, letterSpacing: '0.04em', color: C.mist, marginTop: 22 }}>
          от штрафа после комиссии магазина
        </div>
      </div>
    </NightStage>
  );
};
