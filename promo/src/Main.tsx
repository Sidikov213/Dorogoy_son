import React from 'react';
import { AbsoluteFill, Audio, Sequence, interpolate, staticFile } from 'remotion';
import { Captions } from './kit';
import { Brand } from './scenes/Brand';
import { Hook } from './scenes/Hook';
import { Options } from './scenes/Options';
import { Outro } from './scenes/Outro';
import { Receipt } from './scenes/Receipt';
import { Scan } from './scenes/Scan';
import { Summary } from './scenes/Summary';
import { useFonts } from './fonts';
import { C } from './theme';
import { SFX } from './sfx';
import { SHOTS, TOTAL } from './timeline';

export type MainProps = { bgm: boolean; vo: boolean };

const SCENES: [keyof typeof SHOTS, React.FC][] = [
  ['hook', Hook],
  ['brand', Brand],
  ['options', Options],
  ['scan', Scan],
  ['receipt', Receipt],
  ['summary', Summary],
  ['outro', Outro],
];

export const Main: React.FC<MainProps> = ({ bgm, vo }) => {
  useFonts();
  return (
    <AbsoluteFill style={{ background: C.night }}>
      {SCENES.map(([key, Scene]) => (
        <Sequence key={key} from={SHOTS[key].from} durationInFrames={SHOTS[key].dur} name={key}>
          <Scene />
        </Sequence>
      ))}
      <Captions />
      {vo ? <Audio src={staticFile('audio/vo.mp3')} volume={1} /> : null}
      {bgm ? (
        <Audio
          src={staticFile('audio/bgm/tonight-hiphop.mp3')}
          volume={(fr) =>
            interpolate(fr, [0, 20, 1030, 1044, TOTAL - 24, TOTAL], [0, 0.075, 0.075, 0.2, 0.2, 0], {
              extrapolateLeft: 'clamp',
              extrapolateRight: 'clamp',
            })
          }
        />
      ) : null}
      {SFX.map((s, i) => (
        <Sequence key={i} from={s.from} durationInFrames={s.dur ?? 90} name={`sfx:${s.src}`}>
          <Audio src={staticFile(`audio/sfx/${s.src}`)} volume={s.volume} />
        </Sequence>
      ))}
    </AbsoluteFill>
  );
};
