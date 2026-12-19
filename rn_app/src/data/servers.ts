export type ServerEntry = {
  name: string;
  link: string;
};

const SEPARATORS = ['·', '|', '—', '–', ' - '];

const REGIONAL_BASE = 0x1f1e6;

/** Двухбуквенный код страны → эмодзи-флаг (🇸🇪), если в имени узла флага не было. */
function flagOf(code: string): string {
  if (!/^[A-Z]{2}$/.test(code)) {
    return '';
  }
  return String.fromCodePoint(
    ...[...code].map(letter => REGIONAL_BASE + letter.charCodeAt(0) - 65),
  );
}

/**
 * Имя узла из подписки: «🇸🇪 Швеция · Стокгольм» → флаг, код плашки, страна, город.
 * Флаг отдаём эмодзи: раньше он вырезался и в списке оставались только буквы «SE».
 */
export function describeServer(name: string): {
  flag: string;
  code: string;
  title: string;
  subtitle: string;
} {
  const raw = (name ?? '').trim();
  const flag = [...raw]
    .filter(ch => {
      const point = ch.codePointAt(0) ?? 0;
      return point >= 0x1f1e6 && point <= 0x1f1ff;
    })
    .map(ch => String.fromCharCode((ch.codePointAt(0) ?? 0) - 0x1f1e6 + 65))
    .join('');

  let title = raw.replace(/[\u{1F1E6}-\u{1F1FF}]/gu, '').replace(/^[\s\-–—·|,]+/, '').trim();
  let subtitle = '';
  for (const separator of SEPARATORS) {
    const at = title.indexOf(separator);
    if (at > 0) {
      subtitle = title.slice(at + separator.length).trim();
      title = title.slice(0, at).trim();
      break;
    }
  }

  const letters = title.replace(/[^\p{L}]/gu, '').slice(0, 2).toUpperCase();
  const code = flag || letters || '··';
  return {
    flag: flag ? String.fromCodePoint(...[...flag].map(ch => REGIONAL_BASE + ch.charCodeAt(0) - 65)) : flagOf(code),
    code,
    title: title || raw || 'Узел',
    subtitle,
  };
}
