// Сцена 1 · «Ещё пять минут…» — paper-title-card (letterpress по словам), перекрашенный в ночную палитру
// приложения. Слова вдавливаются ровно тогда, когда их произносит голос. Один акцент — «минут…» угольком.
import React from 'react';
import { AbsoluteFill, Easing, interpolate, useCurrentFrame } from 'remotion';
import { CL, NightStage, monoKicker, ramp, EASE } from '../kit';
import { C, SERIF } from '../theme';
import { SHOTS, cue } from '../timeline';

const T0 = SHOTS.hook.from;
const WORDS = [
  { text: '«Ещё', at: cue('Ещё') - T0 - 2 },
  { text: 'пять', at: cue('пять') - T0 - 2, br: true },
  { text: 'минут…»', at: cue('минут') - T0 - 2, accent: true },
];
const ASK = cue('Знакомо') - T0;

export const Hook: React.FC = () => {
  const frame = useCurrentFrame();
  const accentAt = WORDS[2].at;
  const underline = interpolate(frame, [accentAt + 12, accentAt + 30], [0, 1], {
    ...CL,
    easing: Easing.bezier(0.3, 0, 0.2, 1),
  });
  const askT = ramp(frame, ASK - 2, 12, EASE.out);
  const out = interpolate(frame, [SHOTS.hook.dur - 8, SHOTS.hook.dur], [1, 0], CL);
  return (
    <NightStage glow={{ x: 0.5, y: 0.42, r: 1000, a: 0.2 }}>
      {/* Обложка ленты: звонящий будильник виден с первого кадра */}
      <div style={{ position: 'absolute', left: 0, right: 0, top: 330, textAlign: 'center', opacity: out }}>
        <div style={{ ...monoKicker(34, C.mist), letterSpacing: '0.2em' }}>
          <span style={{ color: C.ember, opacity: 0.55 + 0.45 * Math.abs(Math.sin(frame / 5)) }}>●</span> 07:30 · БУДИЛЬНИК
        </div>
      </div>
      <AbsoluteFill style={{ justifyContent: 'center', alignItems: 'center', opacity: out }}>
        <div style={{ textAlign: 'center', marginTop: -80 }}>
          <div
            style={{
              fontFamily: SERIF,
              fontSize: 196,
              fontWeight: 600,
              fontStyle: 'italic',
              lineHeight: 1.02,
              letterSpacing: '-0.02em',
              color: C.moon,
              display: 'flex',
              flexWrap: 'wrap',
              justifyContent: 'center',
              columnGap: '0.24em',
              width: 960,
            }}
          >
            {WORDS.map((w, i) => {
              const t = interpolate(frame, [w.at, w.at + 9], [0, 1], { ...CL, easing: Easing.bezier(0.2, 0.75, 0.3, 1) });
              return (
                <React.Fragment key={i}>
                  <span
                    style={{
                      display: 'inline-block',
                      opacity: t,
                      transform: `scale(${1.28 - 0.28 * t})`,
                      filter: `blur(${(1 - t) * 7}px)`,
                      color: w.accent ? C.ember : undefined,
                    }}
                  >
                    {w.text}
                  </span>
                  {w.br ? <span style={{ flexBasis: '100%', height: 0 }} /> : null}
                </React.Fragment>
              );
            })}
          </div>
          <div
            style={{
              height: 8,
              width: 300,
              margin: '46px auto 0',
              borderRadius: 4,
              background: C.ember,
              transform: `scaleX(${underline})`,
            }}
          />
          <div style={{ ...monoKicker(40, C.brass), marginTop: 46, opacity: askT, transform: `translateY(${(1 - askT) * 12}px)` }}>
            Знакомо?
          </div>
        </div>
      </AbsoluteFill>
    </NightStage>
  );
};
