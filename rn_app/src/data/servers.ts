export type ServerEntry = {
  name: string;
  link: string;
};

const SEPARATORS = ['·', '|', '—', '–', ' - '];

const REGIONAL_BASE = 0x1f1e6;

/** Названия стран из подписки → ISO-код. Флагов в именах узлов нет, их даёт эта таблица. */
const COUNTRIES: Record<string, string> = {
  австралия: 'AU',
  австрия: 'AT',
  азербайджан: 'AZ',
  албания: 'AL',
  алжир: 'DZ',
  англия: 'GB',
  аргентина: 'AR',
  армения: 'AM',
  беларусь: 'BY',
  бельгия: 'BE',
  болгария: 'BG',
  боливия: 'BO',
  босния: 'BA',
  бразилия: 'BR',
  великобритания: 'GB',
  венгрия: 'HU',
  венесуэла: 'VE',
  вьетнам: 'VN',
  гана: 'GH',
  гватемала: 'GT',
  германия: 'DE',
  голландия: 'NL',
  гонконг: 'HK',
  греция: 'GR',
  грузия: 'GE',
  дания: 'DK',
  доминикана: 'DO',
  египет: 'EG',
  израиль: 'IL',
  индия: 'IN',
  индонезия: 'ID',
  иордания: 'JO',
  ирак: 'IQ',
  иран: 'IR',
  ирландия: 'IE',
  исландия: 'IS',
  испания: 'ES',
  италия: 'IT',
  казахстан: 'KZ',
  канада: 'CA',
  катар: 'QA',
  кения: 'KE',
  кипр: 'CY',
  киргизия: 'KG',
  китай: 'CN',
  колумбия: 'CO',
  корея: 'KR',
  куба: 'CU',
  кувейт: 'KW',
  кыргызстан: 'KG',
  латвия: 'LV',
  ливан: 'LB',
  литва: 'LT',
  люксембург: 'LU',
  малайзия: 'MY',
  мальта: 'MT',
  марокко: 'MA',
  мексика: 'MX',
  молдова: 'MD',
  монголия: 'MN',
  нигерия: 'NG',
  нидерланды: 'NL',
  норвегия: 'NO',
  оаэ: 'AE',
  пакистан: 'PK',
  панама: 'PA',
  парагвай: 'PY',
  перу: 'PE',
  польша: 'PL',
  португалия: 'PT',
  россия: 'RU',
  румыния: 'RO',
  сербия: 'RS',
  сингапур: 'SG',
  словакия: 'SK',
  словения: 'SI',
  сша: 'US',
  таджикистан: 'TJ',
  таиланд: 'TH',
  тайвань: 'TW',
  танзания: 'TZ',
  тунис: 'TN',
  турция: 'TR',
  узбекистан: 'UZ',
  украина: 'UA',
  уругвай: 'UY',
  финляндия: 'FI',
  филиппины: 'PH',
  франция: 'FR',
  хорватия: 'HR',
  чехия: 'CZ',
  чили: 'CL',
  швейцария: 'CH',
  швеция: 'SE',
  эквадор: 'EC',
  эстония: 'EE',
  эфиопия: 'ET',
  юар: 'ZA',
  япония: 'JP',
  australia: 'AU',
  austria: 'AT',
  belgium: 'BE',
  brazil: 'BR',
  canada: 'CA',
  china: 'CN',
  czech: 'CZ',
  denmark: 'DK',
  estonia: 'EE',
  finland: 'FI',
  france: 'FR',
  germany: 'DE',
  greece: 'GR',
  hongkong: 'HK',
  hungary: 'HU',
  iceland: 'IS',
  india: 'IN',
  ireland: 'IE',
  israel: 'IL',
  italy: 'IT',
  japan: 'JP',
  kazakhstan: 'KZ',
  korea: 'KR',
  latvia: 'LV',
  lithuania: 'LT',
  mexico: 'MX',
  moldova: 'MD',
  netherlands: 'NL',
  norway: 'NO',
  poland: 'PL',
  portugal: 'PT',
  romania: 'RO',
  serbia: 'RS',
  singapore: 'SG',
  spain: 'ES',
  sweden: 'SE',
  switzerland: 'CH',
  turkey: 'TR',
  ukraine: 'UA',
  usa: 'US',
  vietnam: 'VN',
};

const COUNTRY_KEYS = Object.keys(COUNTRIES).sort((a, b) => b.length - a.length);

/** Двухбуквенный код страны → эмодзи-флаг (🇸🇪). */
function flagOf(code: string): string {
  if (!/^[A-Z]{2}$/.test(code)) {
    return '';
  }
  return String.fromCodePoint(...[...code].map(letter => REGIONAL_BASE + letter.charCodeAt(0) - 65));
}

function flagEmojiToCode(flag: string): string {
  return [...flag]
    .map(ch => String.fromCharCode((ch.codePointAt(0) ?? 0) - REGIONAL_BASE + 65))
    .join('');
}

function countryCodeByName(name: string): string {
  const lower = name.toLowerCase();
  const hit = COUNTRY_KEYS.find(key => lower.includes(key));
  return hit ? COUNTRIES[hit] : '';
}

/**
 * Имя узла из подписки: «🇸🇪 Швеция · Стокгольм» → флаг, код плашки, страна, город.
 * В подписке флагов обычно нет («Германия TCP · вход МСК»), поэтому код берём ещё и
 * из названия страны — раньше в плашке оставались просто буквы «ГЕ».
 */
export function describeServer(name: string): {
  flag: string;
  code: string;
  title: string;
  subtitle: string;
} {
  const raw = (name ?? '').trim();
  const emojiFlag = [...raw]
    .filter(ch => {
      const point = ch.codePointAt(0) ?? 0;
      return point >= 0x1f1e6 && point <= 0x1f1ff;
    })
    .join('');
  const emojiCode = emojiFlag ? flagEmojiToCode(emojiFlag) : '';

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
  const code = emojiCode || countryCodeByName(raw) || letters || '··';
  return {
    flag: emojiFlag || flagOf(code),
    code,
    title: title || raw || 'Узел',
    subtitle,
  };
}
