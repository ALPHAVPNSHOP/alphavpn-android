const IPV4 = /\b\d{1,3}(?:\.\d{1,3}){3}\b/g;
const IPV6 = /\b(?:[0-9a-f]{1,4}:){2,7}[0-9a-f]{1,4}\b/gi;
const VLESS = /vless:\/\/[^\s"']+/gi;
const UUID = /\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b/gi;
const EMAIL = /\b[\w.+-]+@[\w-]+\.[\w.-]+\b/g;

/**
 * Журнал уходит в поддержку обычным текстом, поэтому адреса, ключи и почту
 * показываем частично: по ним нельзя войти в аккаунт или найти сервер.
 */
export function maskSensitive(text: string): string {
  return text
    .replace(VLESS, match => `vless://${'•'.repeat(Math.min(8, match.length - 8))}`)
    .replace(UUID, '••••••••-••••-••••-••••-••••••••••••')
    .replace(EMAIL, match => {
      const at = match.indexOf('@');
      const name = match.slice(0, at);
      const domain = match.slice(at);
      return `${name.slice(0, 1)}${'•'.repeat(Math.max(1, name.length - 1))}${domain}`;
    })
    .replace(IPV4, match => {
      const parts = match.split('.');
      return `${parts[0]}.•••.•••.${parts[3]}`;
    })
    .replace(IPV6, '••••:••••:••••');
}
