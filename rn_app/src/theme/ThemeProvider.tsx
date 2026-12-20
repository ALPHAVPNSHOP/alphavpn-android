import React, { createContext, useCallback, useContext, useEffect, useMemo, useState } from 'react';
import { call } from '../native';
import { modeFromThemeId, THEMES, THEME_IDS, Theme, ThemeMode } from './theme';

type ThemeContextValue = {
  theme: Theme;
  mode: ThemeMode;
  setMode: (mode: ThemeMode) => void;
  toggle: () => void;
};

const ThemeContext = createContext<ThemeContextValue | null>(null);

export function ThemeProvider({ children }: { children: React.ReactNode }): React.JSX.Element {
  const [mode, setModeState] = useState<ThemeMode>('dark');

  useEffect(() => {
    let alive = true;
    call<number>('theme_get')
      .then(value => {
        if (alive && typeof value === 'number') {
          setModeState(modeFromThemeId(value));
        }
      })
      .catch(() => undefined);
    return () => {
      alive = false;
    };
  }, []);

  const setMode = useCallback((next: ThemeMode) => {
    setModeState(next);
    call('theme_set', { theme: THEME_IDS[next] }).catch(() => undefined);
  }, []);

  // Светлая ↔ тёмная. Чёрная (AMOLED) — это тёмная с выключенным фоном,
  // поэтому переключатель света возвращает именно тёмную, а не чёрную.
  const toggle = useCallback(() => {
    setModeState(current => {
      const next: ThemeMode = current === 'light' ? 'dark' : 'light';
      call('theme_set', { theme: THEME_IDS[next] }).catch(() => undefined);
      return next;
    });
  }, []);

  const value = useMemo<ThemeContextValue>(
    () => ({ theme: THEMES[mode], mode, setMode, toggle }),
    [mode, setMode, toggle],
  );

  return <ThemeContext.Provider value={value}>{children}</ThemeContext.Provider>;
}

export function useTheme(): ThemeContextValue {
  const value = useContext(ThemeContext);
  if (!value) {
    throw new Error('useTheme вызван вне ThemeProvider');
  }
  return value;
}
