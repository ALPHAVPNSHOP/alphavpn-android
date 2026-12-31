/** Запасной адрес: используется, пока ядро не сообщило выбранный рабочий хост. */
export const DEFAULT_HOST = 'https://alphavpnshop.ru';

export function versionUrl(base: string): string {
  return `${base}/download/version.json`;
}

export function configUrl(base: string): string {
  return `${base}/download/app-config.json`;
}

/** Манифест может отдавать APK относительным путём: тогда файл лежит на том же хосте. */
export function absoluteUrl(base: string, url: string): string {
  return url.startsWith('/') ? base + url : url;
}

export type VersionManifest = {
  version?: string;
  versionCode?: number;
  url?: string;
  sha256?: string;
  url32?: string;
  sha256_32?: string;
  size?: number;
  size32?: number;
  notes?: string;
  requiredUpdate?: boolean;
  /** Сервер приостановил показ обновлений: экран не открываем никому. */
  paused?: boolean;
};

export type AppConfig = {
  minVersionCode?: number;
  maintenance?: boolean;
  maintenanceMessage?: string;
  updatesPaused?: boolean;
};

export type UpdateTarget = { url: string; sha256: string; size: number };

/** 32-битным телефонам нужен отдельный APK: сборка делится по ABI. */
export function is32Bit(abi: string): boolean {
  const value = abi.toLowerCase();
  return value.includes('v7a') || value.includes('armeabi') || value.includes('x86');
}

export function pickTarget(manifest: VersionManifest, abi: string): UpdateTarget | null {
  const use32 = is32Bit(abi);
  const url = use32 && manifest.url32 ? manifest.url32 : manifest.url;
  if (!url) {
    return null;
  }
  const sha256 = (use32 ? manifest.sha256_32 : manifest.sha256) ?? '';
  const size = (use32 ? manifest.size32 : manifest.size) ?? 0;
  return { url, sha256, size };
}

export function updateState(
  currentCode: number,
  manifest: VersionManifest | null,
  config: AppConfig | null,
): { available: boolean; required: boolean } {
  const latest = manifest?.versionCode ?? 0;
  const minCode = config?.minVersionCode ?? 0;
  const paused = config?.updatesPaused === true || manifest?.paused === true;
  const available = !paused && latest > 0 && currentCode > 0 && latest > currentCode;
  return {
    available,
    required: available && (manifest?.requiredUpdate === true || (minCode > 0 && currentCode < minCode)),
  };
}

export function formatSize(bytes: number): string {
  if (bytes <= 0) {
    return '';
  }
  const mb = bytes / 1024 ** 2;
  return `${mb.toFixed(mb < 10 ? 1 : 0).replace('.', ',')} МБ`;
}

export async function fetchJson<T>(url: string): Promise<T | null> {
  try {
    const response = await fetch(url);
    if (!response.ok) {
      return null;
    }
    return (await response.json()) as T;
  } catch {
    return null;
  }
}

/** Этапы установки, которые присылает ядро: по ним видно, что процесс жив. */
export type InstallStage =
  | 'downloading'
  | 'verifying'
  | 'preparing'
  | 'awaiting_user'
  | 'installed'
  | 'failed';

export function stageLabel(stage: string | null): string {
  switch (stage) {
    case 'downloading':
      return 'Скачиваем файл';
    case 'verifying':
      return 'Проверяем файл';
    case 'preparing':
      return 'Готовим установку';
    case 'awaiting_user':
      return 'Подтвердите установку в окне Android';
    case 'installed':
      return 'Обновление установлено';
    case 'failed':
      return 'Установка не удалась';
    default:
      return '';
  }
}

/** «34,2 из 68,1 МБ · 50%» — чтобы медленная загрузка не выглядела зависанием. */
export function progressText(done: number, total: number): string {
  if (done <= 0) {
    return '';
  }
  const percent = total > 0 ? Math.min(100, Math.round((done / total) * 100)) : 0;
  if (total <= 0) {
    return formatSize(done);
  }
  return `${formatSize(done)} из ${formatSize(total)} · ${percent}%`;
}

/**
 * Адресная доставка приоритетнее общего манифеста, но только если она новее
 * установленной сборки: иначе устройство откатилось бы на старую версию.
 */
export function chooseManifest(
  base: VersionManifest | null,
  targeted: VersionManifest | null,
  currentCode: number,
): VersionManifest | null {
  if (targeted && (targeted.versionCode ?? 0) > currentCode) {
    return targeted;
  }
  return base;
}
