import { useCallback, useEffect, useState } from 'react';
import { call } from '../native';
import { DEFAULT_THEME_ID, PALETTES, Palette, paletteById } from './palettes';

/**
 * Тема хранится в нативных настройках (ключ theme_id), поэтому одинаково
 * переживает перезапуск и переезд с Flutter-версии.
 */
export function usePalette(): {
  palette: Palette;
  palettes: Palette[];
  select: (id: number) => void;
} {
  const [id, setId] = useState<number>(DEFAULT_THEME_ID);

  useEffect(() => {
    let alive = true;
    call<number>('theme_get')
      .then(value => {
        if (alive && typeof value === 'number') {
          setId(value);
        }
      })
      .catch(() => undefined);
    return () => {
      alive = false;
    };
  }, []);

  const select = useCallback((next: number) => {
    setId(next);
    call('theme_set', { theme: next }).catch(() => undefined);
  }, []);

  return { palette: paletteById(id), palettes: PALETTES, select };
}
