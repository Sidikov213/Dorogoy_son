// Сцена 6 · экран «Итоги» во весь кадр (настоящий снимок). Камера держится на «350 ₽», под цифрой
// угольным маркером прочерчивается линия на «сколько ты проспал», затем страница скользит вниз и
// тормозит (snappy, без пружины) на карточке приюта в такт «сколько получил приют»; латунный ободок.
import React from 'react';
import { AbsoluteFill, Img, interpolate, staticFile, useCurrentFrame } from 'remotion';
import { CL, EASE, Grain, ramp } from '../kit';
import { C, BRASS_RGB } from '../theme';
import { SHOTS, cue } from '../timeline';
import layout from '../layout.json';

const T0 = SHOTS.summary.from;
const SM = layout.summary;
const S = 1080 / 1170;
const N = SM.num350 as number[];
const SH = SM.shelter as number[];
const MARK_AT = cue('сколько') - T0; // «сколько ты проспал»
const GLIDE0 = cue('сколько', cue('проспал', cue('сколько'))) - T0 - 8; // «…и сколько получил приют»
const GLIDE1 = GLIDE0 + 20;

export const Summary: React.FC = () => {
  const frame = useCurrentFrame();
  const fadeIn = ramp(frame, 0, 8, EASE.out);
  // Позиция страницы: сначала шапка, потом карточка приюта по центру кадра (y≈880)
  const shelterCenter = ((SH[1] + SH[3]) / 2) * S;
  const yTop = 120;
  const yShelter = 880 - shelterCenter;
  const glide = ramp(frame, GLIDE0, GLIDE1 - GLIDE0, EASE.snappy);
  const y = yTop + (yShelter - yTop) * glide - 18 * ramp(frame, 0, 60, EASE.smooth) * (1 - glide);
  const zoom = 1 + 0.035 * ramp(frame, 0, 70, EASE.smooth) * (1 - glide) + 0.06 * glide;
  const mark = ramp(frame, MARK_AT, 14, EASE.swift);
  const ring = ramp(frame, GLIDE1 - 4, 12, EASE.out);
  const markX0 = 66 * S;
  const markW = (N[2] - 66) * S;
  return (
    <AbsoluteFill style={{ background: C.night, opacity: fadeIn }}>
      <div
        style={{
          position: 'absolute',
          left: 0,
          top: 0,
          width: 1080,
          height: SM.h * S,
          transformOrigin: `540px ${880 - y}px`,
          transform: `translateY(${y}px) scale(${zoom})`,
        }}
      >
        <Img src={staticFile('tex/summary-page.png')} style={{ width: '100%', height: '100%', display: 'block' }} />
        <div
          style={{
            position: 'absolute',
            left: markX0,
            top: (N[3] + 14) * S,
            width: markW * mark,
            height: 10,
            borderRadius: 5,
            background: C.ember,
            opacity: 1 - glide * 0.6,
          }}
        />
        <div
          style={{
            position: 'absolute',
            left: SH[0] * S - 10,
            top: SH[1] * S - 10,
            width: (SH[2] - SH[0]) * S + 20,
            height: (SH[3] - SH[1]) * S + 20,
            borderRadius: 40,
            border: `3px solid ${C.brass}`,
            opacity: ring,
            boxShadow: `0 0 ${(50 * ring).toFixed(1)}px rgba(${BRASS_RGB},0.55)`,
          }}
        />
      </div>
      {/* Края кадра — в ночь, чтобы обрез страницы не читался */}
      <AbsoluteFill
        style={{
          background: `linear-gradient(180deg, ${C.night} 0%, rgba(13,12,16,0) 9%, rgba(13,12,16,0) 80%, ${C.night} 100%)`,
          pointerEvents: 'none',
        }}
      />
      <Grain opacity={0.06} blend="soft-light" />
      {interpolate(frame, [SHOTS.summary.dur - 8, SHOTS.summary.dur], [0, 1], CL) > 0 ? (
        <AbsoluteFill style={{ background: C.night, opacity: interpolate(frame, [SHOTS.summary.dur - 8, SHOTS.summary.dur], [0, 1], CL) }} />
      ) : null}
    </AbsoluteFill>
  );
};
