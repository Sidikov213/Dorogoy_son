// Сцена 3 · spotlight-hero-card, адаптированный под вертикаль и телефон.
// Тёмный зал → «推闸» лампы (вспышка-откат-стоп) → пятно света ищет по трём точкам → фиксация на телефоне
// со звонящим будильником → косой наезд → телефон всплывает с перелётом и покачивается → контурный луч два
// круга (быстрый яркий, медленный слабый) → в такт голосу загораются три кнопки и три строки прайса сверху
// (3D-заметка C3, здесь — над телефоном) → посадка обратно с ободком света. Параметры — из демо:
// POP bezier(.2,1.25,.3,1) 10f, bob 4px/40f, луч «0.16 1» 14f + 20f, RESEAT bezier(.4,0,.3,1.05) 18f.
import React from 'react';
import { AbsoluteFill, Easing, Img, interpolate, random, staticFile, useCurrentFrame } from 'remotion';
import { CL, EASE, Grain, Phone, ramp } from '../kit';
import { C, BRASS_RGB, MONO, SANS } from '../theme';
import { SHOTS, cue } from '../timeline';
import layout from '../layout.json';

const T0 = SHOTS.options.from;
const DUR = SHOTS.options.dur;
const W = 500; // ширина экрана телефона
const SC = W / 1170;
const BEZEL = Math.round(W * 0.032);
const PH = (W * 2532) / 1170;
const PW_TOTAL = W + BEZEL * 2;
const PH_TOTAL = PH + BEZEL * 2;
const CX = 540;
const CY = 1010;
const R_OUT = W * 0.13 + BEZEL;

const LOCK = 24;
const PUSH0 = 26;
const PUSH1 = 44;
const RISE0 = 42;
const RISE1 = 52;
const RESEAT0 = 172;
const LAND = 190;
const PUSH_EASE = Easing.bezier(0.35, 0, 0.2, 1);
const POP_EASE = Easing.bezier(0.2, 1.25, 0.3, 1);
const RESEAT_EASE = Easing.bezier(0.4, 0, 0.3, 1.05);
const LAMP = '255,238,212';

const TAGS = [
  { label: 'Встал', price: '0 ₽', at: cue('Встал') - T0, rect: layout.ring.wake, color: C.brass },
  { label: 'Ещё 10 минут', price: '30 ₽', at: cue('Ещё', cue('Встал')) - T0, rect: layout.ring.snooze, color: C.ember },
  { label: 'Выключить', price: '50 ₽', at: cue('Выключить') - T0, rect: layout.ring.dismiss, color: C.ember },
];

export const Options: React.FC = () => {
  const frame = useCurrentFrame();
  const lamp = interpolate(frame, [1, 3, 4, 6], [0, 1, 0.62, 1], CL);
  const ST = [4, 9, 11, 16, 18, 22, LOCK];
  const spotX = interpolate(frame, ST, [26, 26, 72, 72, 34, 34, 50], { ...CL, easing: EASE.smooth });
  const spotY = interpolate(frame, ST, [28, 28, 44, 44, 70, 70, 52.5], { ...CL, easing: EASE.smooth });
  const poolBase = interpolate(frame, [16, LOCK, PUSH1], [380, 330, 560], { ...CL, easing: EASE.swift });
  const pulse = interpolate(frame, [LOCK, LOCK + 4, LOCK + 10], [0, 0.06, 0], CL);
  const breathe = 1 + 0.015 * Math.sin((frame - LAND) / 14) * ramp(frame, LAND, 20, EASE.out);
  const poolRx = poolBase * (1 + pulse) * breathe;
  const poolRy = poolBase * 1.45 * (1 + pulse) * breathe;
  const dark = interpolate(frame, [0, LOCK, PUSH1], [0.9, 0.92, 0.94], CL);
  const cardLight = ramp(frame, LOCK + 4, PUSH1 - LOCK - 4, EASE.smooth);

  // Камера и тело телефона
  const push = interpolate(frame, [PUSH0, PUSH1], [0, 1], { ...CL, easing: PUSH_EASE });
  const rise = interpolate(frame, [RISE0, RISE1], [0, 1], { ...CL, easing: POP_EASE });
  const reseat = interpolate(frame, [RESEAT0, LAND], [0, 1], { ...CL, easing: RESEAT_EASE });
  const lift = rise * (1 - reseat);
  const bob = Math.sin(((frame - RISE1) / 40) * Math.PI * 2) * 4 * lift;
  const z = 80 * lift + bob;
  const press = interpolate(frame, [LAND - 4, LAND - 1, LAND], [1, 0.997, 1], CL);
  const landPulse = interpolate(frame, [LAND - 4, LAND, LAND + 14], [0, 1, 0], CL);
  const rotY = -22 * push;
  const rotX = 7 * push;
  const zoom = 1 + 0.12 * push;
  const shadow = `${-14 * lift}px ${16 * lift}px ${16 + 16 * lift}px rgba(10,8,6,${0.45 * lift}), ${-40 * lift}px ${60 * lift}px ${110 * lift}px rgba(10,8,6,${0.5 * lift})`;

  // Насколько телефон в пятне до фиксации (для затемнения самого телефона)
  const dx = ((spotX / 100) * 1080 - CX) / poolRx;
  const dy = ((spotY / 100) * 1920 - CY) / poolRy;
  const inPool = Math.exp(-(dx * dx + dy * dy) * 1.6);
  const phoneDim = (1 - cardLight) * (lamp > 0 ? 0.86 * (1 - inPool) : 0.86);

  // Контурный луч
  const beam1 = interpolate(frame, [54, 68], [0, 1], CL);
  const beam1On = frame >= 53 && frame <= 69;
  const beam2 = interpolate(frame, [74, 94], [0, 1], { ...CL, easing: EASE.swift });
  const beam2On = frame >= 73 && frame <= 95;
  const trail = interpolate(frame, [94, 108], [0.4, 0], CL);

  // Конус света
  const px = (spotX / 100) * 1080;
  const py = (spotY / 100) * 1920;
  const sx = px + 260;
  const sy = -640;
  const coneW = poolRx * 0.55;
  const cone = `${sx - 22}px ${sy}px, ${sx + 22}px ${sy}px, ${px + coneW}px ${py}px, ${px - coneW}px ${py}px`;
  const coneFade = 1 - 0.45 * ramp(frame, PUSH0, 18, EASE.smooth);

  const phoneTransform = `perspective(1800px) rotateY(${rotY}deg) rotateX(${rotX}deg) translateZ(${z}px) scale(${zoom * press})`;
  return (
    <AbsoluteFill style={{ background: '#0a0908' }}>
      {/* Пол: ночной экран приложения, сильно размыт и притушен — чтобы пятну было что освещать */}
      <AbsoluteFill style={{ overflow: 'hidden' }}>
        <Img
          src={staticFile('tex/home.png')}
          style={{
            position: 'absolute',
            width: 1700,
            left: -310,
            top: -120,
            filter: 'blur(9px) brightness(0.55)',
            opacity: 0.32,
            transform: `scale(${1 + 0.03 * push})`,
          }}
        />
      </AbsoluteFill>
      {/* Зал: всё вне пятна притушено (multiply, тёплый чёрный) */}
      <AbsoluteFill
        style={{
          background: `radial-gradient(${(poolRx * 1.35).toFixed(1)}px ${(poolRy * 1.35).toFixed(1)}px at ${spotX}% ${spotY}%, rgba(14,12,10,0) 0%, rgba(14,12,10,0) 26%, rgba(14,12,10,${(dark * 0.25).toFixed(3)}) 44%, rgba(14,12,10,${(dark * 0.62).toFixed(3)}) 62%, rgba(14,12,10,${(dark * 0.9).toFixed(3)}) 80%, rgba(14,12,10,${dark.toFixed(3)}) 100%)`,
          mixBlendMode: 'multiply',
          opacity: lamp,
        }}
      />
      <AbsoluteFill style={{ background: 'rgb(14,12,10)', mixBlendMode: 'multiply', opacity: 0.86 * (1 - lamp) }} />
      <AbsoluteFill
        style={{
          background: `radial-gradient(${(poolRx * 1.2).toFixed(1)}px ${(poolRy * 1.2).toFixed(1)}px at ${spotX}% ${spotY}%, rgba(${LAMP},0.22) 0%, rgba(${LAMP},0.1) 50%, rgba(${LAMP},0) 80%)`,
          mixBlendMode: 'soft-light',
          opacity: lamp,
        }}
      />

      {/* Ободок света в момент посадки */}
      <AbsoluteFill style={{ alignItems: 'center', justifyContent: 'center', pointerEvents: 'none' }}>
        <div
          style={{
            position: 'absolute',
            left: CX - PW_TOTAL / 2 - 10,
            top: CY - PH_TOTAL / 2 - 10,
            width: PW_TOTAL + 20,
            height: PH_TOTAL + 20,
            borderRadius: R_OUT + 10,
            border: `2px solid ${C.brass}`,
            opacity: landPulse,
            boxShadow: `0 0 ${(40 * landPulse).toFixed(1)}px rgba(${BRASS_RGB},0.8)`,
            transform: phoneTransform,
          }}
        />
      </AbsoluteFill>

      {/* Телефон */}
      <div style={{ position: 'absolute', left: CX - PW_TOTAL / 2, top: CY - PH_TOTAL / 2, transform: phoneTransform }}>
        <Phone
          src="tex/ring.png"
          width={W}
          shadow={`0 0 0 1.5px rgba(255,236,205,${(0.25 + 0.5 * cardLight).toFixed(3)}), 0 0 60px rgba(255,214,160,${(0.16 * cardLight).toFixed(3)}), ${lift > 0.01 ? shadow : '0 30px 70px rgba(0,0,0,0.5)'}`}
        >
          {/* Кнопки, которые называет голос: золотая рамка рисуется по контуру */}
          {TAGS.map((t, i) => {
            const [x0, y0, x1, y1] = t.rect;
            const w = (x1 - x0) * SC;
            const h = (y1 - y0) * SC;
            const draw = ramp(frame, t.at, 10, EASE.out);
            const next = TAGS[i + 1];
            const dim = next ? 1 - 0.65 * ramp(frame, next.at, 8, EASE.out) : 1;
            const off = 1;
            if (draw <= 0) return null;
            return (
              <svg
                key={i}
                width={w + 16}
                height={h + 16}
                style={{ position: 'absolute', left: x0 * SC - 8, top: y0 * SC - 8, overflow: 'visible', opacity: dim * off }}
              >
                <rect
                  x={2}
                  y={2}
                  width={w + 12}
                  height={h + 12}
                  rx={(h + 12) / 2}
                  fill="none"
                  stroke={t.color}
                  strokeWidth={4}
                  pathLength={1}
                  strokeDasharray={`${draw} 1`}
                  style={{ filter: `drop-shadow(0 0 8px ${t.color})` }}
                />
              </svg>
            );
          })}
          <AbsoluteFill style={{ background: 'rgb(14,12,10)', opacity: phoneDim }} />
          <AbsoluteFill
            style={{
              background: `linear-gradient(200deg, rgba(${LAMP},0.28), rgba(${LAMP},0) 45%, rgba(20,16,10,0.06) 100%)`,
              opacity: lift,
            }}
          />
        </Phone>
        {(beam1On || beam2On) && lift > 0.4 ? (
          <svg
            width={PW_TOTAL + 8}
            height={PH_TOTAL + 8}
            style={{
              position: 'absolute',
              left: -4,
              top: -4,
              overflow: 'visible',
              opacity: beam1On ? 1 : 0.62,
              filter: `drop-shadow(0 0 6px rgba(${BRASS_RGB},0.9)) drop-shadow(0 0 18px rgba(255,236,200,0.55))`,
            }}
          >
            {[
              [C.brass, beam1On ? 5 : 3.5],
              ['rgba(255,250,238,0.98)', beam1On ? 2.5 : 1.75],
            ].map(([stroke, sw], k) => (
              <rect
                key={k}
                x={2}
                y={2}
                width={PW_TOTAL + 4}
                height={PH_TOTAL + 4}
                rx={R_OUT + 2}
                fill="none"
                stroke={stroke as string}
                strokeWidth={sw as number}
                strokeLinecap="round"
                pathLength={1}
                strokeDasharray="0.16 1"
                strokeDashoffset={-(beam1On ? beam1 : beam2)}
              />
            ))}
          </svg>
        ) : null}
        {trail > 0.01 ? (
          <div
            style={{
              position: 'absolute',
              inset: -4,
              borderRadius: R_OUT + 4,
              border: `1.5px solid ${C.brass}`,
              opacity: trail,
            }}
          />
        ) : null}
      </div>

      {/* Объёмный луч из-под потолка + пылинки */}
      <AbsoluteFill style={{ mixBlendMode: 'screen', pointerEvents: 'none', opacity: lamp * coneFade }}>
        <div style={{ position: 'absolute', inset: 0, filter: 'blur(28px)' }}>
          <div
            style={{
              position: 'absolute',
              inset: 0,
              clipPath: `polygon(${cone})`,
              background: `linear-gradient(${((Math.atan2(py - sy, px - sx) * 180) / Math.PI - 90).toFixed(1)}deg, rgba(${LAMP},0.3) 0%, rgba(${LAMP},0.14) 60%, rgba(${LAMP},0.05) 100%)`,
            }}
          />
        </div>
        <div style={{ position: 'absolute', inset: 0, clipPath: `polygon(${cone})` }}>
          {Array.from({ length: 34 }, (_, i) => {
            const x = random(`dx${i}`) * 1080;
            const y = ((random(`dy${i}`) * 1920 + frame * (0.3 + random(`ds${i}`) * 0.5)) % 1920);
            const s = 1.5 + random(`dz${i}`) * 2.5;
            return (
              <div
                key={i}
                style={{
                  position: 'absolute',
                  left: x,
                  top: y,
                  width: s,
                  height: s,
                  borderRadius: s,
                  background: '#fff1dc',
                  opacity: 0.35 + random(`do${i}`) * 0.4,
                }}
              />
            );
          })}
        </div>
      </AbsoluteFill>

      {/* Прайс над телефоном: три строки загораются в такт голосу */}
      <div style={{ position: 'absolute', left: 130, right: 130, top: 120 }}>
        <div style={{ fontFamily: MONO, fontSize: 32, letterSpacing: '0.14em', color: C.mist, marginBottom: 14, opacity: ramp(frame, 30, 14, EASE.out) }}>
          УТРОМ — ТРИ ВАРИАНТА
        </div>
        {TAGS.map((t, i) => {
          const tin = ramp(frame, t.at - 2, 14, EASE.out);
          const hl = ramp(frame, t.at + 8, 12, EASE.swift);
          if (tin <= 0) return <div key={i} style={{ height: 84 }} />;
          return (
            <div
              key={i}
              style={{
                height: 84,
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'space-between',
                opacity: tin,
                transform: `translateY(${(1 - tin) * 24}px)`,
                filter: tin < 1 ? `blur(${((1 - tin) * 4).toFixed(2)}px)` : undefined,
                borderBottom: `1px solid rgba(243,237,226,0.12)`,
              }}
            >
              <span style={{ fontFamily: SANS, fontWeight: 700, fontSize: 46, color: C.moon, letterSpacing: '-0.01em' }}>{t.label}</span>
              <span style={{ position: 'relative', display: 'inline-block', padding: '2px 14px' }}>
                <span
                  style={{
                    position: 'absolute',
                    left: 0,
                    top: '8%',
                    bottom: '4%',
                    width: `${hl * 100}%`,
                    background: t.color,
                    borderRadius: 8,
                  }}
                />
                <span style={{ position: 'relative', fontFamily: MONO, fontWeight: 600, fontSize: 52, color: t.color }}>
                  {t.price}
                </span>
                {/* Та же цена чернилами, обрезанная по заливке: цифра не пропадает в момент перекраски */}
                <span
                  style={{
                    position: 'absolute',
                    left: 14,
                    top: 2,
                    fontFamily: MONO,
                    fontWeight: 600,
                    fontSize: 52,
                    color: C.ink,
                    clipPath: `inset(0 ${((1 - hl) * 100).toFixed(2)}% 0 -14px)`,
                    whiteSpace: 'nowrap',
                  }}
                >
                  {t.price}
                </span>
              </span>
            </div>
          );
        })}
      </div>
      <Grain opacity={0.07} blend="soft-light" />
    </AbsoluteFill>
  );
};
