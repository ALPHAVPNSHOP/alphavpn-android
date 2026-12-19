export type ServerEntry = {
  code: string;
  country: string;
  city: string;
  mbps: number;
};

/**
 * Заглушка до появления нативного метода со списком серверов:
 * пинг и замер скорости уже есть (ping_server, probe_server).
 */
export const DEMO_SERVERS: ServerEntry[] = [
  { code: 'SE', country: 'Швеция', city: 'Стокгольм', mbps: 536 },
  { code: 'NL', country: 'Нидерланды', city: 'Амстердам', mbps: 457 },
  { code: 'DE', country: 'Германия', city: 'Франкфурт', mbps: 421 },
  { code: 'FI', country: 'Финляндия', city: 'Хельсинки', mbps: 398 },
  { code: 'TR', country: 'Турция', city: 'Стамбул', mbps: 312 },
  { code: 'US', country: 'США', city: 'Нью-Йорк', mbps: 268 },
  { code: 'SG', country: 'Сингапур', city: 'Сингапур', mbps: 184 },
];
