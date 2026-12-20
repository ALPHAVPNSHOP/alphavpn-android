import { Platform } from 'react-native';

export type ThemeMode = 'dark' | 'light' | 'black';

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
    dim: '#8a8a93',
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
    line: '#dcdce2',
    text: '#111114',
    muted: '#6b6b75',
    dim: '#6f6f79',
    red: '#e8102e',
    redSoft: '#fde8ec',
    ok: '#12a94b',
    okSoft: '#e7f7ec',
    track: '#e7e7ec',
    onAd: '#111',
  },
  black: {
    mode: 'black',
    bg: '#000000',
    card: '#0d0d0f',
    card2: '#151518',
    line: '#232327',
    text: '#f2f2f4',
    muted: '#8c8c95',
    dim: '#8a8a93',
    red: '#ff1f3d',
    redSoft: '#2a0e13',
    ok: '#2ee06a',
    okSoft: '#0c2417',
    track: '#1c1c20',
    onAd: '#111',
  },
};

/**
 * Шкала типографики: шесть размеров на всё приложение. Промежуточные
 * значения вроде 12.5 глазом не отличаются, зато плодят несогласованность.
 */
export const FONT = {
  tag: 11,
  body: 13,
  bodyLg: 15,
  h3: 21,
  h2: 26,
  display: 38,
} as const;

/** Шкала отступов с шагом 4: поля и интервалы перестают спорить друг с другом. */
export const SPACING = {
  xs: 4,
  sm: 8,
  md: 12,
  lg: 16,
  xl: 24,
} as const;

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
export const THEME_IDS: Record<ThemeMode, number> = { dark: 0, light: 1, black: 2 };

export function modeFromThemeId(id: number): ThemeMode {
  if (id === THEME_IDS.light) {
    return 'light';
  }
  if (id === THEME_IDS.black) {
    return 'black';
  }
  return 'dark';
}
