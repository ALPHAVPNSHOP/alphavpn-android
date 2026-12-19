export type Palette = {
  id: number;
  key: string;
  name: string;
  /** основной акцент: кольцо, график, активная вкладка */
  accent: string;
  /** «всё защищено»: кольцо при подключении, награды, успех */
  ok: string;
  warn: string;
  bad: string;
  bg: string;
  panel: string;
  line: string;
  text: string;
  muted: string;
  dim: string;
};

const BASE = {
  bg: '#05070a',
  panel: '#0a0f15',
  line: '#1b2430',
  text: '#e8f0f8',
  muted: '#6b7a8c',
  dim: '#3d4a59',
  warn: '#ffb020',
};

/**
 * id совпадает с theme_id, который Flutter-версия писала в SharedPreferences
 * «alphavpn_ui»: при обновлении выбранная тема сохраняется.
 */
export const PALETTES: Palette[] = [
  { id: 0, key: 'cyan', name: 'Циан', accent: '#00e5ff', ok: '#a8ff3e', bad: '#ff2e88', ...BASE },
  { id: 1, key: 'magenta', name: 'Магента', accent: '#ff2e88', ok: '#00e5ff', bad: '#ffb020', ...BASE },
  { id: 2, key: 'lime', name: 'Кислота', accent: '#b6ff2e', ok: '#00e5ff', bad: '#ff2e88', ...BASE },
  { id: 3, key: 'amethyst', name: 'Аметист', accent: '#9d7bff', ok: '#4ff0c0', bad: '#ff2e88', ...BASE },
  { id: 4, key: 'orange', name: 'Закат', accent: '#ff8a2b', ok: '#6ee7ff', bad: '#ff2e88', ...BASE },
  { id: 5, key: 'emerald', name: 'Изумруд', accent: '#2effb0', ok: '#9d7bff', bad: '#ff5c7a', ...BASE },
  { id: 6, key: 'steel', name: 'Сталь', accent: '#c3d3e3', ok: '#4ff0c0', bad: '#ff7a8a', ...BASE },
  {
    id: 7,
    key: 'light',
    name: 'Светлая',
    accent: '#0091c2',
    ok: '#17a86b',
    bad: '#d92d5b',
    warn: '#b26a00',
    bg: '#eef2f7',
    panel: '#ffffff',
    line: '#d7e0ea',
    text: '#0b1220',
    muted: '#5a6a7b',
    dim: '#8b9aab',
  },
];

export const DEFAULT_THEME_ID = 0;

export function paletteById(id: number | null | undefined): Palette {
  return PALETTES.find(p => p.id === id) ?? PALETTES[DEFAULT_THEME_ID];
}

/** Полупрозрачный вариант цвета: рамки, свечения, заливка графика. */
export function withAlpha(hex: string, alpha: number): string {
  const value = hex.replace('#', '');
  const r = parseInt(value.slice(0, 2), 16);
  const g = parseInt(value.slice(2, 4), 16);
  const b = parseInt(value.slice(4, 6), 16);
  return `rgba(${r}, ${g}, ${b}, ${alpha})`;
}
