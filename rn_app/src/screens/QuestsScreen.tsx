import React, { useCallback, useEffect, useRef, useState } from 'react';
import { Text, View } from 'react-native';
import { useAccount } from '../data/account';
import { useNav } from '../nav';
import { call, onEvent } from '../native';
import { track } from '../analytics/track';
import { DISPLAY_FONT } from '../theme/theme';
import { useTheme } from '../theme/ThemeProvider';
import { Field, Hint, Notice } from '../ui/field';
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
  has_token?: boolean;
  bonus_seconds_today?: number;
  bonus_seconds_total?: number;
  day_cap_seconds?: number;
  streak?: number;
  streak_bonus_seconds?: number;
  referral?: Referral;
  quests?: Quest[];
};

const TELEGRAM_URL = 'https://t.me/alphavpnshop';
const PLAY_STORE_URL = 'market://details?id=com.alphavpn.app';
const PLAY_STORE_WEB = 'https://play.google.com/store/apps/details?id=com.alphavpn.app';
/** Сколько ждём сигнал «ролик досмотрен» от Start.io. */
const AD_COMPLETION_TIMEOUT_MS = 90000;
/** Start.io отвечает за 2–5 секунд; 15 секунд хватает и на медленную сеть. */
const AD_LOAD_TIMEOUT_MS = 15000;

function formatBonus(seconds: number): string {
  if (seconds >= 3600) {
    const hours = Math.round((seconds / 3600) * 10) / 10;
    return `${String(hours).replace('.', ',')} ч`;
  }
  return `${Math.round(seconds / 60)} мин`;
}

function needsTrial(message: string): boolean {
  return /пробн|подписк/i.test(message);
}

export function QuestsScreen(): React.JSX.Element {
  const { theme } = useTheme();
  const { push } = useNav();
  const { authenticated, version, reload: reloadAccount } = useAccount();
  const [data, setData] = useState<QuestsResponse | null>(null);
  const [adsAvailable, setAdsAvailable] = useState(true);
  const [adReady, setAdReady] = useState(false);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [note, setNote] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [trialOffer, setTrialOffer] = useState(false);
  const [inviteCode, setInviteCode] = useState('');
  const [inviteBusy, setInviteBusy] = useState(false);
  const poll = useRef<ReturnType<typeof setInterval> | null>(null);
  const cancelWatch = useRef<(() => void) | null>(null);

  const stopPolling = useCallback(() => {
    if (poll.current) {
      clearInterval(poll.current);
      poll.current = null;
    }
  }, []);

  const load = useCallback(async () => {
    try {
      const next = await call<QuestsResponse>('quests_list');
      setData(next);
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
    const check = async () => {
      attempts += 1;
      try {
        const ready = Boolean(await call<boolean>('ads_ready'));
        setAdReady(ready);
        if (ready || attempts >= 10) {
          stopPolling();
          if (!ready) {
            // Без этого карточка навсегда остаётся в «загружается», хотя SDK уже сдался.
            setAdsAvailable(false);
            setError('Роликов сейчас нет — попробуйте позже или вернитесь за наградой завтра.');
          }
        }
      } catch {
        stopPolling();
      }
    };
    // Первая проверка сразу: ролик мог остаться в кэше SDK с прошлого захода.
    check();
    poll.current = setInterval(check, 3000);
  }, [stopPolling]);

  useEffect(() => {
    load();
  }, [authenticated, version, load]);

  useEffect(() => {
    call('ads_init').catch(() => undefined);
    call('ads_load_rewarded').catch(() => undefined);
    watchAdReadiness();
    return () => {
      stopPolling();
      cancelWatch.current?.();
    };
  }, [watchAdReadiness, stopPolling]);

  /** Ждём ответ Start.io о загрузке: `loaded` или `failed` с причиной от SDK. */
  const waitForAd = useCallback(
    (ms: number) =>
      new Promise<{ ok: boolean; message?: string }>(resolve => {
        let done = false;
        let timer: ReturnType<typeof setTimeout> | null = null;
        let off: () => void = () => undefined;
        const finish = (result: { ok: boolean; message?: string }) => {
          if (done) {
            return;
          }
          done = true;
          if (timer) {
            clearTimeout(timer);
          }
          off();
          resolve(result);
        };
        off = onEvent(event => {
          if (event.adEvent === 'loaded') {
            finish({ ok: true });
          }
          if (event.adEvent === 'failed' || event.adEvent === 'unavailable') {
            finish({
              ok: false,
              message: typeof event.message === 'string' ? event.message : undefined,
            });
          }
        });
        timer = setTimeout(() => finish({ ok: false }), ms);
      }),
    [],
  );

  /**
   * Ролик считается просмотренным только по сигналу Start.io `completed`:
   * `ads_show_rewarded` отвечает, что показ начался, а не что его досмотрели.
   */
  const watchRewarded = useCallback(
    () =>
      new Promise<boolean>(resolve => {
        let done = false;
        let timer: ReturnType<typeof setTimeout> | null = null;
        let off: () => void = () => undefined;
        const finish = (watched: boolean) => {
          if (done) {
            return;
          }
          done = true;
          cancelWatch.current = null;
          if (timer) {
            clearTimeout(timer);
          }
          off();
          resolve(watched);
        };
        // Уход с экрана не должен оставлять таймер на 90 секунд.
        cancelWatch.current = () => finish(false);
        off = onEvent(event => {
          if (event.adEvent === 'completed') {
            finish(true);
          }
          if (event.adEvent === 'failed' || event.adEvent === 'unavailable') {
            finish(false);
          }
        });
        timer = setTimeout(() => finish(false), AD_COMPLETION_TIMEOUT_MS);
        call('ads_show_rewarded').catch(() => finish(false));
      }),
    [],
  );

  const claim = useCallback(
    async (quest: Quest, startToken?: string) => {
      setBusyId(quest.id);
      setNote(null);
      setError(null);
      try {
        const result = await call<{ ok?: boolean; granted_label?: string }>('quest_claim', {
          quest_id: quest.id,
          token: startToken,
        });
        setNote(result?.granted_label ? `Начислено: ${result.granted_label}` : 'Награда получена');
        setTrialOffer(false);
        await load();
        await reloadAccount(true);
      } catch (e) {
        const message = e instanceof Error ? e.message : String(e);
        setError(message);
        setTrialOffer(needsTrial(message));
      } finally {
        setBusyId(null);
      }
    },
    [load, reloadAccount],
  );

  /**
   * Квест с внешним действием: сервер выдаёт токен и требует выдержать время, иначе
   * «нажал — и сразу 3 часа» без открытия канала. Ждём молча, пока пользователь
   * в Telegram или Play, и только потом просим награду.
   */
  const runActionQuest = useCallback(
    async (quest: Quest, act: () => Promise<unknown>, token?: string) => {
      setBusyId(quest.id);
      setError(null);
      try {
        const started = token
          ? { token, min_seconds: 0 }
          : await call<{ token: string; min_seconds: number }>('quest_start', { quest_id: quest.id });
        await act();
        const wait = Number(started.min_seconds) || 0;
        for (let left = wait; left > 0; left -= 1) {
          setNote(`Проверяем: осталось ${left} с`);
          await new Promise<void>(resolve => setTimeout(() => resolve(), 1000));
        }
        setNote(null);
        setBusyId(null);
        await claim(quest, started.token);
      } catch (e) {
        setBusyId(null);
        setNote(null);
        setError(e instanceof Error ? e.message : String(e));
      }
    },
    [claim],
  );

  /** Квест выполняется действием: ролик, репост, канал, оценка — и только потом награда. */
  const runQuest = useCallback(
    async (quest: Quest) => {
      if (busyId) {
        return;
      }
      setNote(null);
      setError(null);
      if (quest.id === 'ad') {
        setBusyId('ad');
        setNote('Загружаем ролик…');
        let loaded = adReady;
        if (!loaded) {
          const waiting = waitForAd(AD_LOAD_TIMEOUT_MS);
          call('ads_load_rewarded').catch(() => undefined);
          const result = await waiting;
          loaded = result.ok;
          if (!loaded) {
            setBusyId(null);
            setNote(null);
            setError(
              result.message
                ? `Реклама не загрузилась: ${result.message}`
                : 'Реклама не загрузилась — проверьте интернет и попробуйте ещё раз.',
            );
            return;
          }
        }
        setNote('Показываем ролик…');
        const watched = await watchRewarded();
        setBusyId(null);
        setNote(null);
        setAdReady(false);
        call('ads_load_rewarded').catch(() => undefined);
        watchAdReadiness();
        if (!watched) {
          setError('Ролик не досмотрен — награда не начислена. Попробуйте ещё раз.');
          return;
        }
        await claim(quest);
        return;
      }
      if (quest.id === 'share') {
        await runActionQuest(quest, () =>
          call('share_text', {
            text: 'AlphaVPN — быстрый VPN за 3 дня бесплатно: https://alphavpnshop.ru/',
          }),
        );
        return;
      }
      if (quest.id === 'telegram') {
        await runActionQuest(quest, () =>
          call('open_url', { url: TELEGRAM_URL }).catch(() => undefined),
        );
        return;
      }
      if (quest.id === 'review') {
        await runActionQuest(quest, () =>
          call('open_url', { url: PLAY_STORE_URL }).catch(() =>
            call('open_url', { url: PLAY_STORE_WEB }).catch(() => undefined),
          ),
        );
        return;
      }
      await claim(quest);
    },
    [adReady, busyId, claim, runActionQuest, waitForAd, watchAdReadiness, watchRewarded],
  );

  const startTrial = useCallback(async () => {
    setBusyId('trial');
    setError(null);
    setNote(null);
    try {
      await call('guest');
      track('trial_start');
      setTrialOffer(false);
      setNote('Бесплатный доступ активирован. Теперь квесты начисляют часы.');
      await reloadAccount(true);
      await load();
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e));
    } finally {
      setBusyId(null);
    }
  }, [load, reloadAccount]);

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
  const adQuest = quests.find(quest => quest.id === 'ad' && quest.available);
  const signedIn = data?.signed_in === true;
  // Токен есть, а сервер считает гостем: сессия истекла или почта не подтверждена.
  const sessionExpired = data?.has_token === true && !signedIn;
  const openLogin = () => push({ name: 'login', mode: 'login' });
  const relogin = async () => {
    await call('logout').catch(() => undefined);
    await reloadAccount(true);
    openLogin();
  };
  /** Сервер отдаёт эти квесты только аккаунту: гостю нужен вход, а не «повторите позже». */
  const needsAccount = (quest: Quest) => !quest.available && /аккаунт/i.test(quest.reason);
  const allQuestsLimited =
    quests.length > 0 && quests.every(quest => !quest.available && /лимит/i.test(quest.reason));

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

      {sessionExpired ? (
        <Card style={{ marginTop: 14, padding: 16 }}>
          <Tag label="сессия истекла" tone="grey" />
          <Text style={{ color: theme.text, fontSize: 14, fontWeight: '600', marginTop: 8 }}>
            Сервер видит вас как гостя
          </Text>
          <Text style={{ color: theme.muted, fontSize: 12.5, lineHeight: 18, marginTop: 4 }}>
            Вы вошли в аккаунт, но срок действия входа закончился. Войдите заново — квесты для
            аккаунта сразу откроются.
          </Text>
          <PrimaryButton label="Войти заново" onPress={relogin} style={{ marginTop: 12 }} />
        </Card>
      ) : !signedIn ? (
        <Card style={{ marginTop: 14, padding: 16 }}>
          <Tag label="гостевой режим" tone="grey" />
          <Text style={{ color: theme.text, fontSize: 14, fontWeight: '600', marginTop: 8 }}>
            Войдите в аккаунт
          </Text>
          <Text style={{ color: theme.muted, fontSize: 12.5, lineHeight: 18, marginTop: 4 }}>
            Ролик и ежедневный вход работают и без аккаунта. Репост, канал и оценка открываются
            после входа.
          </Text>
          <PrimaryButton label="Войти" onPress={openLogin} style={{ marginTop: 12 }} />
          <PrimaryButton
            label={busyId === 'trial' ? 'Активируем…' : 'Бесплатный доступ на 3 дня'}
            tone="ghost"
            onPress={busyId ? undefined : startTrial}
            style={{ marginTop: 8 }}
          />
        </Card>
      ) : null}

      {trialOffer ? (
        <Card style={{ marginTop: 14, padding: 16 }}>
          <Tag label="нужен доступ" />
          <Text style={{ color: theme.text, fontSize: 14, fontWeight: '600', marginTop: 8 }}>
            Активируйте бесплатный доступ
          </Text>
          <Text style={{ color: theme.muted, fontSize: 12.5, lineHeight: 18, marginTop: 4 }}>
            Награды начисляются к активной подписке. Пробный доступ на 3 дня даётся один раз на
            устройство.
          </Text>
          <PrimaryButton
            label={busyId === 'trial' ? 'Активируем…' : 'Активировать бесплатно'}
            onPress={busyId ? undefined : startTrial}
            style={{ marginTop: 12 }}
          />
        </Card>
      ) : null}

      <Card style={{ marginTop: 14 }}>
        <View style={{ padding: 16 }}>
          <Tag
            label={adReady ? 'доступен' : adsAvailable ? 'загружается' : 'нет роликов'}
            tone={adReady ? 'red' : 'grey'}
          />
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
            {adQuest
              ? `Досмотрите ролик до конца — и ${adQuest.reward_label} доступа начислит сервер.`
              : 'Короткий ролик внутри приложения. Награда начисляется за досмотренный ролик.'}
          </Text>
          <PrimaryButton
            label={
              busyId === 'ad'
                ? 'Ролик идёт…'
                : adReady
                  ? adQuest
                    ? `Смотреть и получить ${adQuest.reward_label}`
                    : 'Смотреть'
                  : adsAvailable
                    ? 'Ролик загружается'
                    : 'Роликов сейчас нет'
            }
            onPress={adReady && !busyId ? () => (adQuest ? runQuest(adQuest) : watchRewarded()) : undefined}
            style={{ marginTop: 12 }}
          />
          {!adReady ? (
            <Text
              onPress={() => {
                setError(null);
                setAdsAvailable(true);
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
              <View
                style={{ flexDirection: 'row', justifyContent: 'space-between', alignItems: 'baseline' }}>
                <Text style={{ color: theme.text, fontSize: 14, fontWeight: '600' }}>Получено</Text>
                <Text style={{ color: theme.text, fontSize: 14, fontWeight: '700' }}>
                  {formatBonus(data.bonus_seconds_today ?? 0)} из{' '}
                  {formatBonus(data.day_cap_seconds ?? 0)}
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
                <Text style={{ color: theme.muted, fontSize: 12 }}>
                  приглашено: {referral.invited}
                </Text>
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
            <Field
              label="Код друга"
              value={inviteCode}
              onChangeText={setInviteCode}
              placeholder="например AB12CD"
            />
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
      {allQuestsLimited ? (
        <Notice
          text="Дневной лимит бонусов исчерпан — награды снова доступны после 00:00 МСК."
          tone="ok"
        />
      ) : null}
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
            const progress =
              quest.limit > 1 ? `${Math.min(quest.used, quest.limit)}/${quest.limit}` : null;
            const busy = busyId === quest.id;
            const dailyLimit = !quest.available && /лимит/i.test(quest.reason);
            const done = !quest.available && /выполн/i.test(quest.reason);
            return (
              <Row
                key={quest.id}
                last={index === quests.length - 1}
                title={quest.title}
                subtitle={[
                  quest.description,
                  quest.reward_label,
                  progress,
                  !quest.available
                    ? needsAccount(quest)
                      ? 'доступно после входа в аккаунт'
                      : dailyLimit
                        ? null
                        : quest.reason
                    : null,
                ]
                  .filter(Boolean)
                  .join(' · ')}
                trailing={
                  quest.available ? (
                    <Text
                      onPress={busyId ? undefined : () => runQuest(quest)}
                      style={{ color: theme.red, fontSize: 12, fontWeight: '700' }}>
                      {busy ? '…' : quest.id === 'ad' ? 'смотреть' : 'выполнить'}
                    </Text>
                  ) : needsAccount(quest) ? (
                    <Text onPress={openLogin} style={{ color: theme.red, fontSize: 12, fontWeight: '700' }}>
                      войти
                    </Text>
                  ) : dailyLimit ? (
                    <Tag label="на сегодня всё" tone="grey" />
                  ) : done ? (
                    <Tag label="выполнено" tone="grey" />
                  ) : (
                    <Tag label="недоступен" tone="grey" />
                  )
                }
              />
            );
          })}
        </Card>
      )}

      <Hint>
        {allQuestsLimited
          ? 'Награду проверяет сервер: повторные и параллельные начисления блокируются.'
          : 'Награду проверяет сервер: повторные и параллельные начисления блокируются. Лимиты обнуляются в 00:00 по Москве.'}
      </Hint>
    </Screen>
  );
}
