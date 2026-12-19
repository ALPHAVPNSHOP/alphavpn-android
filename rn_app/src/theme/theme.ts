import { Platform } from 'react-native';

export type ThemeMode = 'dark' | 'light';

export type Theme = {
  mode: ThemeMode;
  bg: string;
  card: string;
  card2: string;
  line: string;
  text: string;
  muted: string;
  dim: string;
  red: string;
  redSoft: string;
  ok: string;
  okSoft: string;
  track: string;
  onAd: string;
};

/**
 * Палитра варианта «смешанный»: тёмный фон и красный акцент, светлая тема
 * повторяет ту же геометрию на белом.
 */
export const THEMES: Record<ThemeMode, Theme> = {
  dark: {
    mode: 'dark',
    bg: '#151517',
    card: '#1e1e21',
    card2: '#232327',
    line: '#2b2b31',
    text: '#f2f2f4',
    muted: '#8c8c95',
    dim: '#5c5c64',
    red: '#ff1f3d',
    redSoft: '#331117',
    ok: '#2ee06a',
    okSoft: '#0f2a1a',
    track: '#2b2b31',
    onAd: '#111',
  },
  light: {
    mode: 'light',
    bg: '#ffffff',
    card: '#f4f4f6',
    card2: '#ececf0',
    line: '#e5e5ea',
    text: '#111114',
    muted: '#7c7c86',
    dim: '#b9b9c2',
    red: '#e8102e',
    redSoft: '#fde8ec',
    ok: '#12a94b',
    okSoft: '#e7f7ec',
    track: '#e7e7ec',
    onAd: '#111',
  },
};

/** Широкий шрифт заголовков: в системе Android он есть, на iOS — Avenir. */
export const DISPLAY_FONT = Platform.select({
  android: 'sans-serif-condensed',
  ios: 'AvenirNextCondensed-Bold',
  default: undefined,
});

export const RADIUS = {
  card: 16,
  row: 14,
  tag: 5,
  flag: 4,
  pill: 999,
};

/** Значение theme_id, которым записываем тему в настройки. */
export const THEME_IDS: Record<ThemeMode, number> = { dark: 0, light: 1 };

export function modeFromThemeId(id: number): ThemeMode {
  return id === THEME_IDS.light ? 'light' : 'dark';
}
