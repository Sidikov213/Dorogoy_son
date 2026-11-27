import React from 'react';
import { Composition } from 'remotion';
import { Main, MainProps } from './Main';
import { FPS, HEIGHT, TOTAL, WIDTH } from './timeline';

export const Root: React.FC = () => (
  <Composition
    id="DorogoySonPromo"
    component={Main}
    durationInFrames={TOTAL}
    fps={FPS}
    width={WIDTH}
    height={HEIGHT}
    defaultProps={{ bgm: true, vo: false } satisfies MainProps}
  />
);
