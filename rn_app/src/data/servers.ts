export type ServerEntry = {
  name: string;
  link: string;
};

const SEPARATORS = ['·', '|', '—', '–', ' - '];

/** Имя узла из подписки: «🇸🇪 Швеция · Стокгольм» → код плашки, страна, город. */
export function describeServer(name: string): { code: string; title: string; subtitle: string } {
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
  return { code: flag || letters || '··', title: title || raw || 'Узел', subtitle };
}
