import React, { useCallback, useEffect, useState } from 'react';
import { Pressable, Text, View } from 'react-native';
import { call } from '../native';
import { useTheme } from '../theme/ThemeProvider';
import { DISPLAY_FONT, RADIUS } from '../theme/theme';
import { Bar, Card, PrimaryButton, Screen, SectionTitle, Tag, Title } from '../ui/kit';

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

type QuestsResponse = {
  signed_in?: boolean;
  bonus_seconds_today?: number;
  bonus_seconds_total?: number;
  day_cap_seconds?: number;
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
  const [adReady, setAdReady] = useState(false);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [note, setNote] = useState<string | null>(null);

  const load = useCallback(async () => {
    try {
      setData(await call<QuestsResponse>('quests_list'));
    } catch (e) {
      setNote(e instanceof Error ? e.message : String(e));
    }
    try {
      setAdReady(await call<boolean>('ads_ready'));
    } catch {
      setAdReady(false);
    }
  }, []);

  useEffect(() => {
    load();
    call('ads_load_rewarded').catch(() => undefined);
  }, [load]);

  const watchAd = useCallback(async () => {
    setNote(null);
    try {
      await call('ads_show_rewarded');
      setNote('Ролик засчитан, бонус начислен');
      await load();
    } catch (e) {
      setNote(e instanceof Error ? e.message : String(e));
    }
  }, [load]);

  const claim = useCallback(
    async (quest: Quest) => {
      setBusyId(quest.id);
      setNote(null);
      try {
        const result = await call<{ ok?: boolean; granted_label?: string }>('quest_claim', {
          quest_id: quest.id,
        });
        setNote(result?.granted_label ? `Начислено: ${result.granted_label}` : 'Награда получена');
        await load();
      } catch (e) {
        setNote(e instanceof Error ? e.message : String(e));
      } finally {
        setBusyId(null);
      }
    },
    [load],
  );

  const quests = data?.quests ?? [];
  const todayShare =
    (data?.bonus_seconds_today ?? 0) / Math.max(1, data?.day_cap_seconds ?? 1);

  return (
    <Screen>
      <View style={{ paddingTop: 10 }}>
        <Title>Квесты</Title>
      </View>
      <Text style={{ color: theme.muted, fontSize: 13.5, lineHeight: 20, marginTop: 10 }}>
        Смотрите ролик и получайте часы VPN без оплаты.
      </Text>

      <View
        style={{
          backgroundColor: '#fff',
          borderRadius: 14,
          padding: 14,
          marginTop: 14,
        }}>
        <Tag label={adReady ? 'Доступен' : 'Загружается'} />
        <Text
          style={{
            color: '#111',
            fontFamily: DISPLAY_FONT,
            fontSize: 21,
            fontWeight: '700',
            letterSpacing: 0.5,
            textTransform: 'uppercase',
            marginTop: 10,
          }}>
          Посмотри рекламу
        </Text>
        <Text style={{ color: '#5b6270', fontSize: 12.5, lineHeight: 18, marginTop: 6 }}>
          Короткий ролик внутри приложения — и вы получаете бонусные часы VPN.
        </Text>
        <PrimaryButton
          label={adReady ? 'Смотреть' : 'Ролик грузится'}
          onPress={adReady ? watchAd : undefined}
          style={{ marginTop: 12 }}
        />
      </View>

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
            </View>
          </Card>
        </>
      ) : null}

      <SectionTitle>Задания</SectionTitle>
      {quests.length === 0 ? (
        <Text style={{ color: theme.muted, fontSize: 13 }}>
          Задания появятся, когда сервер отдаст список.
        </Text>
      ) : null}

      {quests.map(quest => {
        const progress = quest.limit > 1 ? `${Math.min(quest.used, quest.limit)}/${quest.limit}` : null;
        return (
          <View
            key={quest.id}
            style={{
              paddingVertical: 16,
              borderBottomWidth: 1,
              borderBottomColor: theme.line,
            }}>
            <Tag label={quest.available ? 'Доступен' : 'Недоступен'} tone={quest.available ? 'red' : 'grey'} />
            <Text
              style={{
                color: theme.text,
                fontFamily: DISPLAY_FONT,
                fontSize: 19,
                fontWeight: '700',
                letterSpacing: 0.4,
                textTransform: 'uppercase',
                marginTop: 9,
              }}>
              {quest.title}
            </Text>
            <Text style={{ color: theme.muted, fontSize: 12.5, lineHeight: 18, marginTop: 6 }}>
              {quest.description}
            </Text>
            <Text style={{ color: theme.muted, fontSize: 12, marginTop: 6 }}>
              {quest.reward_label}
              {progress ? ` · ${progress}` : ''}
              {!quest.available && quest.reason ? ` · ${quest.reason}` : ''}
            </Text>
            {quest.available ? (
              <PrimaryButton
                label={busyId === quest.id ? 'Отправка' : 'Получить'}
                tone="ghost"
                onPress={() => claim(quest)}
                style={{ marginTop: 12 }}
              />
            ) : null}
          </View>
        );
      })}

      {note ? (
        <Pressable onPress={() => setNote(null)} style={{ marginTop: 16 }}>
          <Text style={{ color: theme.muted, fontSize: 12.5, textAlign: 'center' }}>{note}</Text>
        </Pressable>
      ) : null}

      <View style={{ height: 8, backgroundColor: 'transparent', marginTop: 8, borderRadius: RADIUS.card }} />
    </Screen>
  );
}
