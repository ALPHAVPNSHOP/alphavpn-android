import React, { useCallback, useEffect, useRef, useState } from 'react';
import { Text, View } from 'react-native';
import { useAccount } from '../data/account';
import { startPaymentPolling } from '../data/paymentPolling';
import { track } from '../analytics/track';
import { useNav } from '../nav';
import { call } from '../native';
import { DISPLAY_FONT } from '../theme/theme';
import { useTheme } from '../theme/ThemeProvider';
import { Field, Hint, Notice } from '../ui/field';
import { EmptyState } from '../ui/EmptyState';
import { Card, PrimaryButton, Row, Screen, SectionTitle, Tag, Title } from '../ui/kit';

type Plan = {
  id: string;
  name: string;
  days: number;
  price: number;
  description: string;
  popular: boolean;
};

type Order = {
  id?: string;
  order_id?: string;
  plan_name?: string;
  amount?: string;
  status?: string;
  payment_url?: string;
};

type Payment = { order_id?: string; payment_url?: string; reused?: boolean };

export function PlansScreen(): React.JSX.Element {
  const { theme } = useTheme();
  const { pop } = useNav();
  const { reload, account } = useAccount();

  const [plans, setPlans] = useState<Plan[]>([]);
  const [selected, setSelected] = useState<string | null>(null);
  const [promo, setPromo] = useState('');
  const [promoPercent, setPromoPercent] = useState(0);
  const [busy, setBusy] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const cancelPolling = useRef<(() => void) | null>(null);
  const mounted = useRef(true);

  const stopPolling = useCallback(() => {
    cancelPolling.current?.();
    cancelPolling.current = null;
  }, []);

  useEffect(() => {
    mounted.current = true;
    return () => {
      mounted.current = false;
      stopPolling();
    };
  }, [stopPolling]);

  const loadPlans = useCallback(async () => {
    setError(null);
    try {
      const list = await call<Plan[]>('plans');
      const safe = Array.isArray(list) ? list : [];
      setPlans(safe);
      setSelected(current => current ?? (safe.find(plan => plan.popular) ?? safe[0])?.id ?? null);
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e));
    }
  }, []);

  useEffect(() => {
    track('paywall_view');
    loadPlans();
  }, [loadPlans]);

  const run = useCallback(async (key: string, action: () => Promise<void>) => {
    setBusy(key);
    setError(null);
    setNotice(null);
    try {
      await action();
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e));
    } finally {
      setBusy(null);
    }
  }, []);

  const checkPromo = () =>
    run('promo', async () => {
      const result = await call<{ valid: boolean; percent: number; reason: string }>('promo_check', {
        code: promo.trim(),
      });
      if (result?.valid) {
        setPromoPercent(result.percent);
        setNotice(`Промокод принят: скидка ${result.percent}%`);
      } else {
        setPromoPercent(0);
        setError(result?.reason || 'Промокод не подошёл');
      }
    });

  const watchOrder = useCallback(
    (orderId: string) => {
      if (!mounted.current) return;
      stopPolling();
      cancelPolling.current = startPaymentPolling({
        check: async () => {
          const order = await call<Order>('check_order', { order_id: orderId });
          return order?.status ?? '';
        },
        onSettled: status => {
          cancelPolling.current = null;
          if (status === 'paid') {
            setNotice('Оплата прошла, подписка активна. Можно подключаться.');
            void reload(true).catch(() => {});
          } else {
            setError('Заказ ' + (status === 'cancelled' ? 'отменён' : 'не прошёл') + '. Попробуйте ещё раз.');
          }
        },
        onTimeout: () => {
          cancelPolling.current = null;
          setNotice('Платёж ещё обрабатывается. Вернитесь в раздел «Аккаунт» через пару минут.');
        },
      });
    },
    [reload, stopPolling],
  );

  const buy = () =>
    run('buy', async () => {
      if (!selected) {
        throw new Error('Выберите тариф');
      }
      stopPolling();
      const order = await call<Order>('create_order', {
        plan_id: selected,
        promo: promoPercent > 0 ? promo.trim().toUpperCase() : '',
      });
      const orderId = order?.order_id || order?.id || '';
      if (!orderId) {
        throw new Error('Сервер не вернул номер заказа');
      }
      const payment = await call<Payment>('pay_order', { order_id: orderId });
      const url = payment?.payment_url || order?.payment_url || '';
      if (url) {
        await call('open_payment', { url });
        setNotice('Открыли страницу оплаты в браузере. Вернитесь сюда после оплаты — статус обновится сам.');
        watchOrder(orderId);
      } else {
        setNotice('Заказ создан, ссылка на оплату не пришла. Откройте личный кабинет и оплатите там.');
      }
    });

  return (
    <Screen>
      <View style={{ paddingTop: 12 }}>
        <Title>Подписка</Title>
      </View>

      <Notice text={notice} tone="ok" />
      <Notice text={error} tone="error" />

      {account.access ? (
        <Text style={{ color: theme.muted, fontSize: 13, lineHeight: 18, marginTop: 12 }}>
          Сейчас: {account.access}
        </Text>
      ) : null}

      <SectionTitle>Тарифы</SectionTitle>
      <Card>
        {plans.length === 0 ? (
          <EmptyState
            icon="list"
            title="Тарифы не загрузились"
            body="Проверьте соединение и попробуйте ещё раз."
            actionLabel="Загрузить"
            onAction={loadPlans}
          />
        ) : (
          plans.map((plan, index) => {
            const active = plan.id === selected;
            const perDay = plan.days > 0 ? Math.round(plan.price / plan.days) : 0;
            return (
              <View
                key={plan.id}
                style={
                  plan.popular && !active ? { backgroundColor: theme.redSoft } : undefined
                }>
                <Row
                  last={index === plans.length - 1}
                  onPress={() => setSelected(plan.id)}
                  title={plan.name}
                  subtitle={[
                    plan.days ? `${plan.days} дн` : null,
                    plan.description || (plan.popular ? 'выбор большинства' : null),
                  ]
                    .filter(Boolean)
                    .join(' · ')}
                  trailing={
                    <View style={{ alignItems: 'flex-end', gap: 4 }}>
                      <Text
                        style={{
                          color: theme.text,
                          fontFamily: DISPLAY_FONT,
                          fontSize: 21,
                          fontWeight: '700',
                        }}>
                        {plan.price} ₽
                      </Text>
                      {perDay > 0 ? (
                        <Text style={{ color: theme.muted, fontSize: 11 }}>
                          {perDay} ₽ в день
                        </Text>
                      ) : null}
                      {active ? <Tag label="выбран" /> : plan.popular ? <Tag label="хит" tone="grey" /> : null}
                    </View>
                  }
                />
              </View>
            );
          })
        )}
      </Card>

      <SectionTitle>Промокод</SectionTitle>
      <Field label="Код" value={promo} onChangeText={setPromo} placeholder="например WINTER" />
      <PrimaryButton
        label={busy === 'promo' ? 'Проверяем…' : 'Применить промокод'}
        tone="ghost"
        onPress={busy ? undefined : checkPromo}
        style={{ marginTop: 12 }}
      />

      <PrimaryButton
        label={busy === 'buy' ? 'Создаём заказ…' : 'Перейти к оплате'}
        onPress={busy ? undefined : buy}
        style={{ marginTop: 24 }}
      />
      <Hint>
        Оплата открывается в браузере. После неё вернитесь в приложение: статус заказа проверяется
        автоматически, подписка включится сама.
      </Hint>

      <PrimaryButton label="Назад" tone="ghost" onPress={pop} style={{ marginTop: 16 }} />
    </Screen>
  );
}
