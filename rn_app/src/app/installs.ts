import { call } from '../native';
import { InstallReport, VersionManifest } from '../update/update';

const INSTALL_URL = 'https://alphavpnshop.ru/api/app/install';

type AppVersion = { code?: number; name?: string; abi?: string; model?: string; os?: string };
type AccountIdentity = { authenticated?: boolean; email?: string } | null;

export type DeviceProfile = {
  installId: string;
  code: number;
  name: string;
  abi: string;
  model: string;
  os: string;
  email: string;
};

export async function deviceProfile(): Promise<DeviceProfile | null> {
  try {
    const [version, installId, identity] = await Promise.all([
      call<AppVersion>('app_version').catch(() => null),
      call<string>('trial_identifier').catch(() => ''),
      call<AccountIdentity>('account_identity').catch(() => null),
    ]);
    if (!installId || !version?.code) {
      return null;
    }
    return {
      installId,
      code: version.code,
      name: version.name ?? '',
      abi: version.abi ?? '',
      model: version.model ?? '',
      os: version.os ?? '',
      email: identity?.authenticated ? (identity.email ?? '') : '',
    };
  } catch {
    return null;
  }
}

/**
 * Сообщает серверу, что приложение установлено и с какой версией.
 * Ответ может содержать адресное обновление — доставку для этого устройства,
 * либо отзыв сборки: тогда сервер просит уйти на другую версию.
 */
export async function reportInstallReport(
  profile?: DeviceProfile | null,
  extra?: { stage?: string; error?: string },
): Promise<InstallReport | null> {
  const device = profile ?? (await deviceProfile());
  if (!device) {
    return null;
  }
  const abort = new AbortController();
  const timer = setTimeout(() => abort.abort(), 6000);
  try {
    const response = await fetch(INSTALL_URL, {
      method: 'POST',
      signal: abort.signal,
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        install_id: device.installId,
        version_code: device.code,
        version_name: device.name,
        abi: device.abi,
        model: device.model,
        os: device.os,
        account: device.email,
        stage: extra?.stage ?? '',
        error: extra?.error ?? '',
      }),
    });
    if (!response.ok) {
      return null;
    }
    const data = (await response.json()) as {
      update?: VersionManifest | null;
      revoked?: boolean;
      reason?: string;
    };
    const update = data?.update ?? null;
    return {
      update: update && (update.versionCode ?? 0) > device.code ? update : null,
      revoked: data?.revoked === true,
      reason: typeof data?.reason === 'string' ? data.reason : '',
    };
  } catch {
    return null;
  } finally {
    clearTimeout(timer);
  }
}

/** Только манифест доставки: отзыв сборки этой функцией не виден. */
export async function reportInstall(
  profile?: DeviceProfile | null,
  extra?: { stage?: string; error?: string },
): Promise<VersionManifest | null> {
  const report = await reportInstallReport(profile, extra);
  return report?.update ?? null;
}

/** Этап установки уходит на сервер: по нему видно, где именно встало обновление. */
export async function reportStage(stage: string, error?: string): Promise<void> {
  await reportInstall(undefined, { stage, error });
}
