import React, { useCallback, useEffect, useState } from 'react';
import { Text, View } from 'react-native';
import { showAlert } from '../ui/alert';
import { useAccount } from '../data/account';
import { useNav } from '../nav';
import { call } from '../native';
import { useTheme } from '../theme/ThemeProvider';
import { Hint, Notice } from '../ui/field';
import { Bar, Card, PrimaryButton, Row, Screen, SectionTitle, Tag, Title } from '../ui/kit';

type Device = {
  hwid: string;
  platform: string;
  os_version: string;
  model: string;
  updated_at: string;
};

type DevicesResponse = {
  total: number;
  limit: number;
  remaining: number;
  devices: Device[];
};

type Order = {
  id: string;
  plan_name: string;
  amount: string;
  status: string;
  created_at: string;
  payment_url?: string | null;
};

const STATUS_LABELS: Record<string, string> = {
  paid: 'Оплачен',
  pending: 'Ждёт оплаты',
  created: 'Ждёт оплаты',
  cancelled: 'Отменён',
  failed: 'Ошибка',
  refunded: 'Возврат',
};

function statusLabel(status: string): string {
  return STATUS_LABELS[status] ?? status ?? '—';
}

function deviceTitle(device: Device): string {
  const parts = [device.model, device.os_version].filter(Boolean);
  return parts.length > 0 ? parts.join(' · ') : device.platform || 'Устройство';
}

export function AccountScreen(): React.JSX.Element {
  const { theme } = useTheme();
  const { push, reset } = useNav();
  const { account, reload, authenticated } = useAccount();

  const [devices, setDevices] = useState<DevicesResponse | null>(null);
  const [orders, setOrders] = useState<Order[]>([]);
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  const loadIdentity = useCallback(async () => {
    try {
      const identity = await call<{ authenticated: boolean; email: string }>('account_identity');
      if (identity?.authenticated) {
        const [nextDevices, nextOrders] = await Promise.all([
          call<DevicesResponse>('devices').catch(() => null),
          call<Order[]>('account_orders').catch(() => []),
        ]);
        setDevices(
          nextDevices
            ? { ...nextDevices, devices: Array.isArray(nextDevices.devices) ? nextDevices.devices : [] }
            : null,
        );
        setOrders(Array.isArray(nextOrders) ? nextOrders : []);
      } else {
        setDevices(null);
        setOrders([]);
      }
      setError(null);
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e));
    }
  }, []);

  useEffect(() => {
    loadIdentity();
  }, [loadIdentity]);

  const run = useCallback(
    async (action: () => Promise<void>, done?: string) => {
      setBusy(true);
      setError(null);
      setNotice(null);
      try {
        await action();
        if (done) {
          setNotice(done);
        }
      } catch (e) {
        setError(e instanceof Error ? e.message : String(e));
      } finally {
        setBusy(false);
      }
    },
    [],
  );

  const logout = () =>
    run(async () => {
      await call('logout');
      await reload(true);
      await loadIdentity();
    }, 'Вы вышли из аккаунта');

  const removeDevice = (device: Device) =>
    showAlert(
      'Отключить устройство',
      `${deviceTitle(device)} потеряет доступ к подписке. Продолжить?`,
      [
        { text: 'Отмена', style: 'cancel' },
        {
          text: 'Отключить',
          style: 'destructive',
          onPress: () =>
            run(async () => {
              await call('device_delete', { hwid: device.hwid });
              const list = await call<DevicesResponse>('devices');
              setDevices({
                ...list,
                devices: Array.isArray(list?.devices) ? list.devices : [],
              });
            }),
        },
      ],
    );

  const startTrial = () =>
    run(async () => {
      await call('guest');
      await reload(true);
      await loadIdentity();
    }, 'Пробный доступ активирован');

  if (!authenticated) {
    return (
      <Screen>
        <View style={{ paddingTop: 10 }}>
          <Title>Аккаунт</Title>
        </View>
        <Notice text={notice} tone="ok" />
        <Notice text={error} tone="error" />
        <Card style={{ marginTop: 16 }}>
          <Row
            title="Вы не вошли"
            subtitle="подписка, устройства и поддержка привязаны к аккаунту"
            trailing={<Tag label="гость" tone="grey" />}
          />
        </Card>
        <PrimaryButton
          label="Войти"
          onPress={() => push({ name: 'login', mode: 'login' })}
          style={{ marginTop: 18 }}
        />
        <PrimaryButton
          label="Зарегистрироваться"
          tone="ghost"
          onPress={() => push({ name: 'login', mode: 'register' })}
          style={{ marginTop: 10 }}
        />
        <PrimaryButton
          label={busy ? 'Подождите…' : 'Попробовать бесплатно'}
          tone="ghost"
          onPress={busy ? undefined : startTrial}
          style={{ marginTop: 10 }}
        />
        <Hint>
          Пробный доступ даётся один раз на устройство и работает 3 дня. Потом нужен аккаунт с
          подпиской.
        </Hint>
      </Screen>
    );
  }

  const usagePercent = Number.parseFloat(account.usage);

  return (
    <Screen>
      <View style={{ paddingTop: 10 }}>
        <Title>Аккаунт</Title>
      </View>

      <Notice text={notice} tone="ok" />
      <Notice text={error} tone="error" />

      <SectionTitle>Профиль</SectionTitle>
      <Card>
        <Row title={account.email || 'Аккаунт'} subtitle="почта аккаунта" trailing={<Tag label="вход" />} last />
      </Card>

      <SectionTitle>Подписка</SectionTitle>
      <Card>
        <Row title={account.access || 'Нет активной подписки'} subtitle={account.traffic || 'трафик неизвестен'} />
        <View style={{ paddingHorizontal: 16, paddingBottom: 14 }}>
          <Bar
            value={
              Number.isFinite(usagePercent) ? Math.min(1, Math.max(0, usagePercent / 100)) : 0
            }
          />
        </View>
        <Row
          title="Действует до"
          subtitle={account.expiry || '—'}
          trailing={
            <Text style={{ color: theme.text, fontSize: 13, fontWeight: '700' }}>
              {account.daysText || ''}
            </Text>
          }
        />
        <Row
          title="Устройства"
          subtitle={account.devicesText || (devices ? `${devices.total} из ${devices.limit}` : '—')}
          last
        />
      </Card>

      <PrimaryButton
        label="Купить или продлить"
        onPress={() => push({ name: 'plans' })}
        style={{ marginTop: 16 }}
      />

      <SectionTitle>Устройства</SectionTitle>
      <Card>
        {devices === null ? (
          <Row last title="Не удалось загрузить" subtitle="потяните раздел ещё раз" onPress={loadIdentity} />
        ) : devices.devices.length === 0 ? (
          <Row last title="Пока одно устройство" subtitle="это" />
        ) : (
          devices.devices.map((device, index) => (
            <Row
              key={device.hwid || String(index)}
              last={index === devices.devices.length - 1}
              title={deviceTitle(device)}
              subtitle={device.updated_at ? `активно: ${device.updated_at}` : device.platform}
              trailing={
                <Text
                  onPress={() => removeDevice(device)}
                  style={{ color: theme.red, fontSize: 12, fontWeight: '700' }}>
                  отключить
                </Text>
              }
            />
          ))
        )}
      </Card>

      <SectionTitle>Заказы</SectionTitle>
      <Card>
        {orders.length === 0 ? (
          <Row last title="Заказов нет" subtitle="оплата подписки появится здесь" />
        ) : (
          orders.slice(0, 5).map((order, index) => {
            const waiting = ['pending', 'created'].includes((order.status ?? '').toLowerCase());
            const payable = waiting && Boolean(order.payment_url);
            return (
              <Row
                key={order.id || String(index)}
                last={index === Math.min(orders.length, 5) - 1}
                title={order.plan_name || 'Подписка'}
                subtitle={`${statusLabel(order.status)}${order.created_at ? ` · ${order.created_at}` : ''}`}
                onPress={
                  payable
                    ? () =>
                        run(async () => {
                          await call('open_payment', { url: order.payment_url });
                          setNotice('Открыли страницу оплаты заказа');
                        })
                    : undefined
                }
                trailing={
                  <Text style={{ color: payable ? theme.red : theme.text, fontSize: 13, fontWeight: '700' }}>
                    {payable ? 'оплатить' : order.amount ? `${order.amount} ₽` : ''}
                  </Text>
                }
              />
            );
          })
        )}
      </Card>

      <SectionTitle>Ещё</SectionTitle>
      <Card>
        <Row
          icon="doc"
          title="Личный кабинет на сайте"
          subtitle="оплата, чеки и история — в браузере"
          onPress={() =>
            run(async () => {
              await call('open_web_cabinet');
            })
          }
        />
        <Row
          icon="list"
          title="Через VPN"
          subtitle="какие приложения ходят только через туннель"
          onPress={() => push({ name: 'split' })}
        />
        <Row
          icon="shield"
          title="Поддержка"
          subtitle="обращения и переписка"
          onPress={() => push({ name: 'support' })}
        />
        <Row
          icon="doc"
          title="Журнал событий"
          subtitle="пригодится, если что-то не работает"
          onPress={() => push({ name: 'logs' })}
          last
        />
      </Card>

      <PrimaryButton
        label="Выйти из аккаунта"
        tone="ghost"
        onPress={() =>
          showAlert('Выйти из аккаунта?', 'Подписка останется, но устройства и поддержка станут недоступны до входа.', [
            { text: 'Отмена', style: 'cancel' },
            { text: 'Выйти', style: 'destructive', onPress: logout },
          ])
        }
        style={{ marginTop: 16 }}
      />
      <PrimaryButton label="На главную" tone="ghost" onPress={reset} style={{ marginTop: 10 }} />
    </Screen>
  );
}
