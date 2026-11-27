// Сцена 2 · brand-ink-open: перекрестье угольком → «Дорогой сон» побуквенно (letterpress + отблеск под буквой)
// → печатная строка моно → полная секунда покоя → уход вверх. «Пробуждение»: ночь сменяется бумагой чека.
import React from 'react';
import { AbsoluteFill, Easing, interpolate, useCurrentFrame } from 'remotion';
import { CL, Grain } from '../kit';
import { C, MONO, SERIF } from '../theme';
import { SHOTS, cue } from '../timeline';

const T0 = SHOTS.brand.from;
const DUR = SHOTS.brand.dur;
const WORDMARK = 'Дорогой сон';
const KICK_LINES = ['будильник, в котором поспать', 'ещё стоит денег'];
const KICK = KICK_LINES.join('\n');
const WM_START = cue('Дорогой') - T0 - 4; // первая буква — вместе со словом
const KICK_START = cue('будильник') - T0;
const OUT0 = DUR - 10;

export const Brand: React.FC = () => {
  const frame = useCurrentFrame();
  // Восход бумаги снизу вверх (10f), уход в ночь в последние 8f.
  const wipe = interpolate(frame, [0, 10], [100, 0], { ...CL, easing: Easing.bezier(0.65, 0, 0.35, 1) });
  const toNight = interpolate(frame, [DUR - 9, DUR], [100, 0], { ...CL, easing: Easing.bezier(0.65, 0, 0.35, 1) });
  const vDraw = interpolate(frame, [6, 15], [100, 0], { ...CL, easing: Easing.bezier(0.3, 0, 0.2, 1) });
  const hDraw = interpolate(frame, [14, 24], [100, 0], CL);
  const crossFade = interpolate(frame, [30, 40], [1, 0], CL);

  const perChar = 0.7;
  const kickChars = Math.floor(Math.max(0, frame - KICK_START) / perChar);
  const kickDone = KICK_START + KICK.length * perChar;
  const cursorOn = frame >= KICK_START && (frame < kickDone || (frame < OUT0 - 2 && Math.floor((frame - kickDone) / 6) % 2 === 0));

  const out = interpolate(frame, [OUT0, OUT0 + 7], [0, 1], { ...CL, easing: Easing.bezier(0.4, 0, 0.5, 1) });
  const shown = KICK.slice(0, kickChars);
  return (
    <AbsoluteFill style={{ background: C.night }}>
      <AbsoluteFill style={{ background: C.paper, clipPath: `inset(${wipe}% 0 0 0)` }}>
        <AbsoluteFill
          style={{ background: 'radial-gradient(900px 700px at 50% 44%, rgba(255,252,244,0.85), rgba(255,252,244,0) 70%)' }}
        />
        <Grain opacity={0.09} blend="multiply" />
        <AbsoluteFill style={{ justifyContent: 'center', alignItems: 'center' }}>
          <div style={{ textAlign: 'center', opacity: 1 - out, transform: `translateY(${-out * 40}px) scale(${1 - out * 0.12})` }}>
            <svg width={80} height={80} viewBox="0 0 64 64" style={{ display: 'block', margin: '0 auto 48px', opacity: crossFade }}>
              <line x1={32} y1={2} x2={32} y2={62} stroke={C.ember} strokeWidth={5} strokeLinecap="round" pathLength={100} strokeDasharray={100} strokeDashoffset={vDraw} />
              <line x1={2} y1={32} x2={62} y2={32} stroke={C.ember} strokeWidth={5} strokeLinecap="round" pathLength={100} strokeDasharray={100} strokeDashoffset={hDraw} />
            </svg>
            <div
              style={{
                fontFamily: SERIF,
                fontStyle: 'italic',
                fontSize: 168,
                fontWeight: 600,
                color: C.ink,
                letterSpacing: '-0.02em',
                lineHeight: 1,
                whiteSpace: 'pre',
                display: 'inline-flex',
                alignItems: 'flex-end',
              }}
            >
              {WORDMARK.split('').map((ch, i) => {
                const delay = WM_START + i * 3;
                const t = interpolate(frame, [delay, delay + 12], [0, 1], { ...CL, easing: Easing.bezier(0.2, 0.7, 0.25, 1) });
                const g = interpolate(frame, [delay + 8, delay + 12, delay + 16], [0, 1, 0], CL);
                return (
                  <span
                    key={i}
                    style={{
                      position: 'relative',
                      display: 'inline-block',
                      opacity: t,
                      transform: `scale(${1.6 - 0.6 * t})`,
                      transformOrigin: 'center bottom',
                      filter: `blur(${(1 - t) * 6}px)`,
                    }}
                  >
                    {ch === ' ' ? ' ' : ch}
                    <span
                      style={{
                        position: 'absolute',
                        left: '50%',
                        bottom: -4,
                        transform: 'translateX(-50%)',
                        width: `${g * 100}%`,
                        height: 3,
                        background: C.ember,
                        opacity: g,
                        borderRadius: 2,
                      }}
                    />
                  </span>
                );
              })}
            </div>
            <div
              style={{
                fontFamily: MONO,
                fontSize: 34,
                letterSpacing: '0.12em',
                color: C.inkSoft,
                textTransform: 'uppercase',
                marginTop: 44,
                minHeight: 100,
                lineHeight: 1.45,
                whiteSpace: 'pre',
              }}
            >
              {shown}
              <span
                style={{
                  display: 'inline-block',
                  width: 18,
                  height: 34,
                  marginLeft: 6,
                  verticalAlign: '-5px',
                  background: C.ember,
                  opacity: cursorOn ? 0.9 : 0,
                }}
              />
            </div>
          </div>
        </AbsoluteFill>
      </AbsoluteFill>
      <AbsoluteFill style={{ background: C.night, clipPath: `inset(0 0 ${toNight}% 0)` }} />
    </AbsoluteFill>
  );
};
