import React, { useCallback, useEffect, useRef, useState } from 'react';
import { Text, View } from 'react-native';
import { call } from '../native';
import { DISPLAY_FONT } from '../theme/theme';
import { useTheme } from '../theme/ThemeProvider';
import { Field, Notice } from '../ui/field';
import { Bar, Card, PrimaryButton, Row, Screen, SectionTitle, Tag, Title } from '../ui/kit';

type Quest = {
  id: string;
  title: string;
  description: string;
  reward_label: string;
  reward_seconds: number;
  limit: number;
  used: number;
  once: boolean;
  available: boolean;
  reason: string;
};

type Referral = {
  code?: string;
  link?: string;
  invited?: number;
  inviter_seconds?: number;
  invitee_seconds?: number;
};

type QuestsResponse = {
  signed_in?: boolean;
  bonus_seconds_today?: number;
  bonus_seconds_total?: number;
  day_cap_seconds?: number;
  streak?: number;
  streak_bonus_seconds?: number;
  referral?: Referral;
  quests?: Quest[];
};

function formatBonus(seconds: number): string {
  if (seconds >= 3600) {
    const hours = Math.round((seconds / 3600) * 10) / 10;
    return `${String(hours).replace('.', ',')} ч`;
  }
  return `${Math.round(seconds / 60)} мин`;
}

export function QuestsScreen(): React.JSX.Element {
  const { theme } = useTheme();
  const [data, setData] = useState<QuestsResponse | null>(null);
  const [adsAvailable, setAdsAvailable] = useState(true);
  const [adReady, setAdReady] = useState(false);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [note, setNote] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [inviteCode, setInviteCode] = useState('');
  const [inviteBusy, setInviteBusy] = useState(false);
  const poll = useRef<ReturnType<typeof setInterval> | null>(null);

  const stopPolling = useCallback(() => {
    if (poll.current) {
      clearInterval(poll.current);
      poll.current = null;
    }
  }, []);

  const load = useCallback(async () => {
    try {
      setData(await call<QuestsResponse>('quests_list'));
      setError(null);
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e));
    }
    try {
      setAdsAvailable(Boolean(await call<boolean>('ads_available')));
    } catch {
      setAdsAvailable(false);
    }
  }, []);

  // Реклама грузится в фоне: опрашиваем готовность, иначе кнопка навсегда остаётся серой.
  const watchAdReadiness = useCallback(() => {
    stopPolling();
    let attempts = 0;
    poll.current = setInterval(async () => {
      attempts += 1;
      try {
        const ready = Boolean(await call<boolean>('ads_ready'));
        setAdReady(ready);
        if (ready || attempts >= 10) {
          stopPolling();
          if (!ready) {
            setError('Реклама не загрузилась: проверьте интернет и попробуйте ещё раз.');
          }
        }
      } catch {
        stopPolling();
      }
    }, 3000);
  }, [stopPolling]);

  useEffect(() => {
    load();
    call('ads_init').catch(() => undefined);
    call('ads_load_rewarded').catch(() => undefined);
    watchAdReadiness();
    return stopPolling;
  }, [load, watchAdReadiness, stopPolling]);

  const watchAd = useCallback(async () => {
    setNote(null);
    setError(null);
    try {
      await call('ads_show_rewarded');
      setNote('Ролик засчитан, бонус начислен');
      setAdReady(false);
      await load();
      call('ads_load_rewarded').catch(() => undefined);
      watchAdReadiness();
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e));
      setAdReady(false);
      call('ads_load_rewarded').catch(() => undefined);
      watchAdReadiness();
    }
  }, [load, watchAdReadiness]);

  const claim = useCallback(
    async (quest: Quest) => {
      setBusyId(quest.id);
      setNote(null);
      setError(null);
      try {
        const result = await call<{ ok?: boolean; granted_label?: string }>('quest_claim', {
          quest_id: quest.id,
        });
        setNote(result?.granted_label ? `Начислено: ${result.granted_label}` : 'Награда получена');
        await load();
      } catch (e) {
        setError(e instanceof Error ? e.message : String(e));
      } finally {
        setBusyId(null);
      }
    },
    [load],
  );

  const applyInvite = useCallback(async () => {
    setInviteBusy(true);
    setNote(null);
    setError(null);
    try {
      await call('referral_apply', { code: inviteCode.trim() });
      setInviteCode('');
      setNote('Код принят: бонусные часы начислены вам и пригласившему');
      await load();
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e));
    } finally {
      setInviteBusy(false);
    }
  }, [inviteCode, load]);

  const quests = Array.isArray(data?.quests) ? data.quests : [];
  const referral = data?.referral ?? {};
  const inviteLink = referral.link || (referral.code ? `alphavpn://ref?code=${referral.code}` : '');
  const todayShare = (data?.bonus_seconds_today ?? 0) / Math.max(1, data?.day_cap_seconds ?? 1);

  return (
    <Screen>
      <View style={{ paddingTop: 10 }}>
        <Title>Квесты</Title>
      </View>
      <Text style={{ color: theme.muted, fontSize: 13.5, lineHeight: 20, marginTop: 10 }}>
        Смотрите ролик и получайте часы VPN без оплаты.
      </Text>

      <Notice text={note} tone="ok" />
      <Notice text={error} tone="error" />

      <Card style={{ marginTop: 14 }}>
        <View style={{ padding: 16 }}>
          <Tag label={adReady ? 'доступен' : adsAvailable ? 'загружается' : 'недоступен'} tone={adReady ? 'red' : 'grey'} />
          <Text
            style={{
              color: theme.text,
              fontFamily: DISPLAY_FONT,
              fontSize: 21,
              fontWeight: '700',
              letterSpacing: 0.5,
              textTransform: 'uppercase',
              marginTop: 10,
            }}>
            Посмотри рекламу
          </Text>
          <Text style={{ color: theme.muted, fontSize: 12.5, lineHeight: 18, marginTop: 6 }}>
            Короткий ролик внутри приложения — и вы получаете бонусные часы VPN.
          </Text>
          <PrimaryButton
            label={adReady ? 'Смотреть' : adsAvailable ? 'Ролик загружается' : 'Реклама недоступна'}
            onPress={adReady ? watchAd : undefined}
            style={{ marginTop: 12 }}
          />
          {!adReady ? (
            <Text
              onPress={() => {
                setError(null);
                call('ads_load_rewarded').catch(() => undefined);
                watchAdReadiness();
              }}
              style={{ color: theme.muted, fontSize: 12, textAlign: 'center', marginTop: 10 }}>
              Загрузить ролик ещё раз
            </Text>
          ) : null}
        </View>
      </Card>

      {data ? (
        <>
          <SectionTitle>Бонус сегодня</SectionTitle>
          <Card>
            <View style={{ padding: 16 }}>
              <View style={{ flexDirection: 'row', justifyContent: 'space-between', alignItems: 'baseline' }}>
                <Text style={{ color: theme.text, fontSize: 14, fontWeight: '600' }}>Получено</Text>
                <Text style={{ color: theme.text, fontSize: 14, fontWeight: '700' }}>
                  {formatBonus(data.bonus_seconds_today ?? 0)} из {formatBonus(data.day_cap_seconds ?? 0)}
                </Text>
              </View>
              <View style={{ marginTop: 10 }}>
                <Bar value={todayShare} />
              </View>
              <Text style={{ color: theme.muted, fontSize: 12, marginTop: 10 }}>
                Всего за всё время: {formatBonus(data.bonus_seconds_total ?? 0)}
              </Text>
              {(data.streak ?? 0) > 0 ? (
                <Text style={{ color: theme.muted, fontSize: 12, marginTop: 4 }}>
                  Серия: {data.streak} дн. подряд
                  {(data.streak_bonus_seconds ?? 0) > 0
                    ? `, сегодня бонус +${formatBonus(data.streak_bonus_seconds ?? 0)}`
                    : ''}
                </Text>
              ) : null}
            </View>
          </Card>
        </>
      ) : null}

      {referral.code ? (
        <>
          <SectionTitle>Пригласите друга</SectionTitle>
          <Card style={{ padding: 16 }}>
            <Text style={{ color: theme.text, fontSize: 13, lineHeight: 19 }}>
              Вы получаете {formatBonus(referral.inviter_seconds ?? 0)}, друг —{' '}
              {formatBonus(referral.invitee_seconds ?? 0)} после активации пробного доступа.
            </Text>
            <View style={{ flexDirection: 'row', alignItems: 'center', gap: 12, marginTop: 12 }}>
              <Text
                style={{
                  color: theme.red,
                  fontSize: 15,
                  fontWeight: '700',
                  letterSpacing: 1.5,
                  paddingHorizontal: 12,
                  paddingVertical: 7,
                  borderRadius: 10,
                  backgroundColor: theme.redSoft,
                  overflow: 'hidden',
                }}>
                {referral.code}
              </Text>
              {(referral.invited ?? 0) > 0 ? (
                <Text style={{ color: theme.muted, fontSize: 12 }}>приглашено: {referral.invited}</Text>
              ) : null}
            </View>
            <PrimaryButton
              label="Пригласить"
              tone="ghost"
              style={{ marginTop: 12 }}
              onPress={() =>
                call('share_text', {
                  text: `AlphaVPN: мой код ${referral.code}. Подключайтесь: ${inviteLink}`,
                }).catch(() => undefined)
              }
            />
            <Field label="Код друга" value={inviteCode} onChangeText={setInviteCode} placeholder="например AB12CD" />
            <PrimaryButton
              label={inviteBusy ? 'Проверяем…' : 'Применить код'}
              tone="ghost"
              style={{ marginTop: 10 }}
              onPress={inviteBusy ? undefined : applyInvite}
            />
          </Card>
        </>
      ) : null}

      <SectionTitle>Задания</SectionTitle>
      {quests.length === 0 ? (
        <Card>
          <Row
            last
            title="Список пуст"
            subtitle="нажмите, чтобы запросить задания ещё раз"
            onPress={load}
          />
        </Card>
      ) : (
        <Card>
          {quests.map((quest, index) => {
            const progress = quest.limit > 1 ? `${Math.min(quest.used, quest.limit)}/${quest.limit}` : null;
            return (
              <Row
                key={quest.id}
                last={index === quests.length - 1}
                title={quest.title}
                subtitle={[
                  quest.description,
                  quest.reward_label,
                  progress,
                  !quest.available ? quest.reason : null,
                ]
                  .filter(Boolean)
                  .join(' · ')}
                trailing={
                  quest.available ? (
                    <Text
                      onPress={() => claim(quest)}
                      style={{ color: theme.red, fontSize: 12, fontWeight: '700' }}>
                      {busyId === quest.id ? '…' : 'получить'}
                    </Text>
                  ) : (
                    <Tag label="недоступен" tone="grey" />
                  )
                }
              />
            );
          })}
        </Card>
      )}
    </Screen>
  );
}
