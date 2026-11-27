// Сцена 7 · logo-shrink-wordmark-lockup, вертикальный вариант. Иконка приложения (полумесяц-монета с ₽)
// схлопывается 5.4→1 (inOutCubic) с торможением +6% (sin), затем уходит вверх, уступая место; буквы
// «Дорогой сон» въезжают по одной (stagger (0.7−0.46)/n от карточки, переведено в кадры), слоган — угольком,
// целой строкой, ниже названия на уровень. Затем ≥1 с полного покоя.
import React from 'react';
import { AbsoluteFill, Img, interpolate, staticFile, useCurrentFrame } from 'remotion';
import { CL, EASE, NightStage, clamp01, ramp } from '../kit';
import { C, MONO, SERIF } from '../theme';
import { SHOTS, cue } from '../timeline';

const T0 = SHOTS.outro.from;
const WORD = 'Дорогой сон';
const ICON = 300;
const inOutCubic = (x: number) => (x < 0.5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2);
const TAG_AT = cue('Проспал', cue('Дорогой', 900)) - T0;

export const Outro: React.FC = () => {
  const frame = useCurrentFrame();
  const shrink = inOutCubic(clamp01((frame - 2) / 20));
  const brake = interpolate(frame, [18, 30], [0, 1], CL);
  const scale = 8.5 + (1 - 8.5) * shrink + Math.sin(Math.PI * brake) * 0.06;
  const glow = 1 - ramp(frame, 8, 22, EASE.out);
  const up = inOutCubic(clamp01((frame - 22) / 14));
  const iconY = 700 - 150 * up;
  const n = WORD.length;
  const tagT = ramp(frame, Math.max(TAG_AT, 46), 14, EASE.out);
  const foot = ramp(frame, TAG_AT + 34, 16, EASE.out);
  return (
    <NightStage glow={{ x: 0.5, y: 0.4, r: 1100, a: 0.24 }}>
      <AbsoluteFill>
        <div
          style={{
            position: 'absolute',
            left: 540 - ICON / 2,
            top: iconY - ICON / 2,
            width: ICON,
            height: ICON,
            transform: `scale(${scale})`,
            filter: glow > 0.01 ? `drop-shadow(0 0 ${(60 * glow).toFixed(1)}px rgba(233,200,140,${(0.6 * glow).toFixed(2)}))` : undefined,
          }}
        >
          <Img src={staticFile('tex/icon.png')} style={{ width: '100%', height: '100%' }} />
        </div>
        <div
          style={{
            position: 'absolute',
            left: 0,
            right: 0,
            top: 820,
            textAlign: 'center',
            fontFamily: SERIF,
            fontStyle: 'italic',
            fontWeight: 600,
            fontSize: 150,
            letterSpacing: '-0.02em',
            lineHeight: 1,
            color: C.moon,
            whiteSpace: 'pre',
          }}
        >
          {WORD.split('').map((ch, i) => {
            const start = 24 + i * (16 / n);
            const t = EASE.out(clamp01((frame - start) / 10));
            return (
              <span key={i} style={{ display: 'inline-block', opacity: t, transform: `translateY(${(1 - t) * 14}px)` }}>
                {ch === ' ' ? ' ' : ch}
              </span>
            );
          })}
        </div>
        <div
          style={{
            position: 'absolute',
            left: 0,
            right: 0,
            top: 1010,
            textAlign: 'center',
            fontFamily: SERIF,
            fontStyle: 'italic',
            fontWeight: 500,
            fontSize: 66,
            color: C.ember,
            opacity: tagT,
            transform: `translateY(${(1 - tagT) * 10}px)`,
          }}
        >
          Проспал — покормил собаку.
        </div>
        <div
          style={{
            position: 'absolute',
            left: 0,
            right: 0,
            top: 1360,
            textAlign: 'center',
            fontFamily: MONO,
            fontSize: 32,
            letterSpacing: '0.06em',
            color: 'rgba(243,237,226,0.78)',
            opacity: foot,
            lineHeight: 1.55,
          }}
        >
          ПРОТОТИП · ДЕНЬГИ ДЕМО
          <br />
          ПРИЮТ-ПАРТНЁР — К ЗАПУСКУ
          <br />
          <span style={{ color: C.mist }}>github.com/Sidikov213/Dorogoy_son</span>
        </div>
      </AbsoluteFill>
    </NightStage>
  );
};
