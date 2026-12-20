import React, { useCallback, useEffect, useState } from 'react';
import { AppState, Pressable, StatusBar, Text, View } from 'react-native';
import { SafeAreaProvider, useSafeAreaInsets } from 'react-native-safe-area-context';
import { useAccount } from './src/data/account';
import { track } from './src/analytics/track';
import { NavProvider, useNav } from './src/nav';
import { Routes } from './src/nav/Routes';
import { call, onEvent } from './src/native';
import { MainScreen } from './src/screens/MainScreen';
import { QuestsScreen } from './src/screens/QuestsScreen';
import { ServersScreen } from './src/screens/ServersScreen';
import { SettingsScreen } from './src/screens/SettingsScreen';
import { ThemeProvider, useTheme } from './src/theme/ThemeProvider';
import { UpdateProvider, useUpdate } from './src/update/UpdateProvider';
import { Icon, IconName } from './src/ui/kit';
import { ScreenBoundary } from './src/ui/ScreenBoundary';

type Tab = 'main' | 'servers' | 'quests' | 'settings';

const TABS: { id: Tab; label: string; icon: IconName }[] = [
  { id: 'main', label: 'Главная', icon: 'home' },
  { id: 'servers', label: 'Серверы', icon: 'globe' },
  { id: 'quests', label: 'Квесты', icon: 'gift' },
  { id: 'settings', label: 'Настройки', icon: 'gear' },
];

function Root(): React.JSX.Element {
  const { theme } = useTheme();
  const insets = useSafeAreaInsets();
  const { stack, push } = useNav();
  const { reload: reloadAccount } = useAccount();
  const update = useUpdate();
  const [tab, setTab] = useState<Tab>('main');
  const [questCount, setQuestCount] = useState(0);

  const refreshQuests = useCallback(async () => {
    try {
      const data = await call<{ quests?: { available?: boolean }[] }>('quests_list');
      setQuestCount((data?.quests ?? []).filter(quest => quest.available).length);
    } catch {
      // гость без сети: счётчик остаётся нулевым
    }
  }, []);

  useEffect(() => {
    track('app_open');
    call('boot_ok').catch(() => undefined);
    call('take_deep_link').catch(() => undefined);
    call('request_notification_permission').catch(() => undefined);
    call('ads_init').catch(() => undefined);
    refreshQuests();

    // Первый запуск: короткое знакомство. Гость по ссылке получает пригласившего.
    call<boolean>('onboarding_seen')
      .then(seen => {
        if (!seen) {
          push({ name: 'onboarding' });
        }
      })
      .catch(() => undefined);
    call<string>('take_ref_code')
      .then(code => {
        if (code) {
          return call('referral_apply', { code });
        }
        return undefined;
      })
      .catch(() => undefined);
  }, [push, refreshQuests]);

  useEffect(
    () =>
      onEvent(event => {
        if (event.importedSubscription || event.inviteCode) {
          // Ссылку из кабинета могли добавить в работающее приложение: список узлов меняется.
          reloadAccount(true);
          refreshQuests();
        }
      }),
    [refreshQuests, reloadAccount],
  );

  // Возврат из браузера после оплаты и переход по ссылке: подписка могла измениться.
  useEffect(() => {
    const subscription = AppState.addEventListener('change', state => {
      if (state === 'active') {
        call('take_deep_link').catch(() => undefined);
        reloadAccount(true);
        refreshQuests();
      }
    });
    return () => subscription.remove();
  }, [reloadAccount, refreshQuests]);

  return (
    <View style={{ flex: 1, backgroundColor: theme.bg, paddingTop: insets.top }}>
      <StatusBar barStyle={theme.mode === 'light' ? 'dark-content' : 'light-content'} />

      {update.maintenance ? (
        <Text
          style={{
            color: theme.text,
            backgroundColor: theme.redSoft,
            paddingVertical: 12,
            paddingHorizontal: 16,
            fontSize: 13,
            lineHeight: 18,
          }}>
          {update.maintenanceMessage || 'Идут технические работы: возможны перебои с подключением.'}
        </Text>
      ) : null}

      <View style={{ flex: 1 }}>
        {tab === 'main' ? (
          <ScreenBoundary name="Главная">
            <MainScreen
              questCount={questCount}
              onOpenQuests={() => setTab('quests')}
              onOpenServers={() => setTab('servers')}
            />
          </ScreenBoundary>
        ) : null}
        {tab === 'servers' ? (
          <ScreenBoundary name="Серверы">
            <ServersScreen />
          </ScreenBoundary>
        ) : null}
        {tab === 'quests' ? (
          <ScreenBoundary name="Квесты">
            <QuestsScreen />
          </ScreenBoundary>
        ) : null}
        {tab === 'settings' ? (
          <ScreenBoundary name="Настройки">
            <SettingsScreen />
          </ScreenBoundary>
        ) : null}
      </View>

      <View
        style={{
          flexDirection: 'row',
          justifyContent: 'space-around',
          paddingTop: 12,
          paddingBottom: insets.bottom + 8,
          backgroundColor: theme.bg,
          borderTopWidth: 1,
          borderTopColor: theme.line,
        }}>
        {TABS.map(item => {
          const active = item.id === tab;
          return (
            <Pressable
              key={item.id}
              onPress={() => {
                setTab(item.id);
                if (item.id === 'quests') {
                  refreshQuests();
                  call('quests_opened').catch(() => undefined);
                }
              }}
              style={{ alignItems: 'center', gap: 8, paddingHorizontal: 8, paddingBottom: 8 }}>
              <Icon name={item.icon} color={active ? theme.red : theme.muted} size={22} />
              <Text
                style={{
                  color: active ? theme.red : theme.muted,
                  fontSize: 11,
                  fontWeight: '600',
                  letterSpacing: 0.6,
                  textTransform: 'uppercase',
                }}>
                {item.label}
              </Text>
              <View
                style={{
                  position: 'absolute',
                  bottom: 0,
                  left: 8,
                  right: 8,
                  height: 2,
                  borderRadius: 2,
                  backgroundColor: active ? theme.red : 'transparent',
                }}
              />
            </Pressable>
          );
        })}
      </View>

      <Routes stack={stack} />
    </View>
  );
}

export default function App(): React.JSX.Element {
  return (
    <SafeAreaProvider>
      <ThemeProvider>
        <NavProvider>
          <UpdateProvider>
            <Root />
          </UpdateProvider>
        </NavProvider>
      </ThemeProvider>
    </SafeAreaProvider>
  );
}
