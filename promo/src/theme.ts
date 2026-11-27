import type React from 'react';

// Токены из дизайн-системы приложения (lib/ui/theme.dart) — видео не придумывает свою палитру.
export const C = {
  night: '#0D0C10',
  nightRaised: '#17161C',
  nightHigh: '#201E26',
  nightLine: '#2C2A33',
  moon: '#F3EDE2',
  mist: '#8D8895',
  mistDeep: '#5A5662',
  paper: '#EFE6D6',
  paperDeep: '#E2D6C1',
  ink: '#191613',
  inkSoft: '#6F665B',
  ember: '#FF5A2C',
  emberDeep: '#D8431B',
  brass: '#E9C88C',
  brassDeep: '#C9A36A',
};
export const EMBER_RGB = '255,90,44';
export const BRASS_RGB = '233,200,140';

export const SERIF = 'Cormorant, Georgia, serif';
export const SANS = 'Manrope, system-ui, sans-serif';
export const MONO = 'JetBrainsMono, ui-monospace, monospace';

// Время в рамке «дорогой» эстетики: Cormorant SemiBold курсив, как BigTime в приложении.
export const display = (size: number, color: string = C.moon): React.CSSProperties => ({
  fontFamily: SERIF,
  fontStyle: 'italic',
  fontWeight: 600,
  fontSize: size,
  lineHeight: 0.95,
  letterSpacing: `${-size * 0.025}px`,
  color,
});
