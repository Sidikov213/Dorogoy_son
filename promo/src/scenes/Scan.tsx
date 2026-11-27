// Сцена 4 · scan-bracket-sweep: карточка с личным QR (настоящий снимок из приложения) всплывает 0.86→1,
// четыре L-скобки падают по очереди (stagger 0.022, 0.055 каждая, перелёт ~8%), затем полоса света
// проходит 5 раз (t 0.17→0.95, inOutSine, 12% паузы в конце прохода), хвост тянется за полосой и меняет
// сторону вместе с направлением. Карточка неподвижна — читает только свет. Свет — уголёк приложения.
// В такт «пройди 20 шагов» под карточкой заполняются 20 следов и крутится счётчик.
import React from 'react';
import { AbsoluteFill, Img, staticFile, useCurrentFrame } from 'remotion';
import { DigitRoll, EASE, NightStage, clamp01, lerp, ramp } from '../kit';
import { C, EMBER_RGB, MONO, SERIF } from '../theme';
import { SHOTS, cue } from '../timeline';
import layout from '../layout.json';

const T0 = SHOTS.scan.from;
const DUR = SHOTS.scan.dur;
const S = 0.62;
const DW = layout.qrCard.w * S; // ≈ 554
const DH = layout.qrCard.h * S; // ≈ 613
const DX = (1080 - DW) / 2;
const DY = 520;
const PASSES = 5;
const TAIL = 150;
const ARM = 64; // плечо скобки, пересчитано под размер карточки (≤ 1/4 короткой стороны)
const STEP_AT = cue('пройди') - T0;
const inOutSin = (x: number) => 0.5 - Math.cos(Math.PI * clamp01(x)) / 2;
const seg = (t: number, a: number, b: number, e: (x: number) => number = (x) => x) => e(clamp01((t - a) / (b - a)));

const scanAt = (t: number) => {
  const sp = seg(t, 0.17, 0.95);
  const raw = sp * PASSES;
  const pi = Math.min(PASSES - 1, Math.floor(raw));
  const local = clamp01((raw - pi) / 0.88);
  const dir = pi % 2 === 0 ? 1 : -1;
  const prog = inOutSin(local);
  return { y: dir > 0 ? prog * DH : DH - prog * DH, dir };
};

const CORNERS = [
  { x: -14, y: -14, d: `M2 ${ARM}V2h${ARM - 2}`, dx: -1, dy: -1 },
  { x: DW + 14 - ARM - 2, y: -14, d: `M2 2h${ARM - 2}v${ARM - 2}`, dx: 1, dy: -1 },
  { x: DW + 14 - ARM - 2, y: DH + 14 - ARM - 2, d: `M${ARM} 2v${ARM - 2}H2`, dx: 1, dy: 1 },
  { x: -14, y: DH + 14 - ARM - 2, d: `M${ARM} ${ARM}H2V2`, dx: -1, dy: 1 },
];

export const Scan: React.FC = () => {
  const frame = useCurrentFrame();
  const t = frame / (DUR - 1);
  const dt = 1 / (DUR - 1);
  const dp = seg(t, -0.04, 0.11, EASE.snappy); // карточка уже проступает в первом кадре сцены
  const { y, dir } = scanAt(t);
  const speed = Math.abs(scanAt(t + dt / 2).y - scanAt(t - dt / 2).y);
  const PEAK = (DH * Math.PI) / 2 / (((0.78 * DUR) / PASSES) * 0.88);
  const tail = TAIL * Math.pow(clamp01(speed / PEAK), 0.75);
  const clipOp = seg(t, 0.16, 0.2) * (1 - seg(t, 0.93, 0.99));
  const titleT = ramp(frame, -6, 14, EASE.out);
  const stepsT = ramp(frame, STEP_AT - 4, 10, EASE.out);
  return (
    <NightStage glow={{ x: 0.5, y: 0.4, r: 1000, a: 0.18 }}>
      <div style={{ position: 'absolute', left: 0, right: 0, top: 190, textAlign: 'center', opacity: titleT, transform: `translateY(${(1 - titleT) * 16}px)` }}>
        <div style={{ fontFamily: MONO, fontSize: 32, letterSpacing: '0.12em', color: C.brass }}>ШАГ 1 · СВОЙ QR В ВАННОЙ</div>
        <div style={{ fontFamily: SERIF, fontStyle: 'italic', fontWeight: 600, fontSize: 104, color: C.moon, lineHeight: 1.05, marginTop: 14, letterSpacing: '-0.02em' }}>
          Встать — 0 ₽
        </div>
      </div>

      <div style={{ position: 'absolute', left: DX, top: DY, width: DW, height: DH }}>
        <div
          style={{
            position: 'absolute',
            inset: 0,
            transform: `scale(${lerp(0.86, 1, dp)})`,
            opacity: clamp01(dp * 3),
            filter: `drop-shadow(0 ${lerp(40, 18, dp)}px ${lerp(80, 40, dp)}px rgba(0,0,0,0.55))`,
          }}
        >
          <Img src={staticFile('tex/qr-card.png')} style={{ width: '100%', height: '100%', display: 'block' }} />
        </div>
        {/* Полоса скана: обрезана по карточке */}
        <div style={{ position: 'absolute', inset: '6px 0', overflow: 'hidden', opacity: clipOp }}>
          <div style={{ position: 'absolute', left: 0, right: 0, top: 0, height: 0, transform: `translateY(${y.toFixed(2)}px)` }}>
            <div
              style={{
                position: 'absolute',
                left: 0,
                right: 0,
                height: tail,
                top: dir > 0 ? -tail : 0,
                mixBlendMode: 'multiply',
                background: `linear-gradient(${dir > 0 ? 180 : 0}deg, rgba(${EMBER_RGB},0) 0%, rgba(${EMBER_RGB},0.07) 55%, rgba(${EMBER_RGB},0.24) 100%)`,
              }}
            />
            <div
              style={{
                position: 'absolute',
                left: 0,
                right: 0,
                top: -9,
                height: 18,
                background: `linear-gradient(180deg, rgba(${EMBER_RGB},0) 0%, rgba(${EMBER_RGB},0.3) 50%, rgba(${EMBER_RGB},0) 100%)`,
              }}
            />
            <div
              style={{
                position: 'absolute',
                left: 0,
                right: 0,
                top: -1.5,
                height: 3,
                background: `linear-gradient(90deg, rgba(${EMBER_RGB},0.55) 0%, rgb(${EMBER_RGB}) 18%, #ffb08f 50%, rgb(${EMBER_RGB}) 82%, rgba(${EMBER_RGB},0.55) 100%)`,
                boxShadow: `0 0 6px rgba(${EMBER_RGB},0.8)`,
              }}
            />
          </div>
        </div>
        {/* L-скобки */}
        {CORNERS.map((c, i) => {
          const t0 = 0.08 + i * 0.022;
          const a = seg(t, t0, t0 + 0.03);
          const p = EASE.overshoot(clamp01((t - t0) / 0.055));
          const off = (1 - p) * 14;
          return (
            <svg
              key={i}
              width={ARM + 4}
              height={ARM + 4}
              style={{ position: 'absolute', left: c.x + c.dx * off, top: c.y + c.dy * off, opacity: a, overflow: 'visible' }}
            >
              <path d={c.d} fill="none" stroke={C.brass} strokeWidth={4} strokeLinecap="round" strokeLinejoin="round" />
            </svg>
          );
        })}
      </div>

      {/* Шаг 2: 20 следов */}
      <div style={{ position: 'absolute', left: 0, right: 0, top: DY + DH + 64, textAlign: 'center', opacity: stepsT }}>
        <div style={{ display: 'flex', justifyContent: 'center', alignItems: 'baseline', gap: 18 }}>
          <span style={{ fontFamily: MONO, fontSize: 32, letterSpacing: '0.12em', color: C.brass }}>ШАГ 2 ·</span>
          <DigitRoll value="20" delay={STEP_AT} size={44} color={C.moon} />
          <span style={{ fontFamily: MONO, fontSize: 32, letterSpacing: '0.12em', color: C.brass }}>ШАГОВ</span>
        </div>
        <div style={{ display: 'flex', justifyContent: 'center', gap: 10, marginTop: 22 }}>
          {Array.from({ length: 20 }, (_, i) => {
            const on = ramp(frame, STEP_AT + i * 1.0, 4, EASE.out);
            return (
              <div
                key={i}
                style={{
                  width: 16,
                  height: 26,
                  borderRadius: 10,
                  marginTop: i % 2 ? 10 : 0,
                  background: on > 0.5 ? C.ember : 'rgba(243,237,226,0.14)',
                  transform: `scale(${0.7 + 0.3 * on})`,
                }}
              />
            );
          })}
        </div>
      </div>
    </NightStage>
  );
};
