import React, { useEffect, useState } from 'react';
import { Text, View } from 'react-native';
import { useNav } from '../nav';
import { call } from '../native';
import { useTheme } from '../theme/ThemeProvider';
import { Card, PrimaryButton, Screen, Title } from '../ui/kit';
import { TunnelArt } from './onboarding/TunnelArt';

type Slide = { title: string; body: string };

const SLIDES: Slide[] = [
  {
    title: 'Один туннель для всего',
    body: 'AlphaVPN шифрует трафик телефона целиком: сайты, приложения и мессенджеры идут через один защищённый канал. Включается одной кнопкой на главном экране.',
  },
  {
    title: 'Серверы из вашей подписки',
    body: 'Во вкладке «Серверы» только ваши узлы. Нажмите на узел — туннель переключится на него. Кнопка «Лучший» замерит пинг и выберет самый быстрый, звёздочка закрепит любимый наверху.',
  },
  {
    title: 'Разрешение и защита при обрыве',
    body: 'При первом подключении Android спросит разрешение на VPN — без него туннель не поднять. В настройках включите Kill Switch: тогда при обрыве трафик не уйдёт в обход VPN, а приложение само попробует восстановить соединение.',
  },
  {
    title: 'Подписка и квесты',
    body: 'Подписку можно продлить в приложении, а квесты за просмотр ролика добавляют дни бесплатно. Аккаунт нужен, чтобы работали устройства, оплата и поддержка.',
  },
];

export function OnboardingScreen(): React.JSX.Element {
  const { theme } = useTheme();
  const { pop } = useNav();
  const [index, setIndex] = useState(0);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    call('onboarding_mark_seen').catch(() => undefined);
  }, []);

  const slide = SLIDES[index];
  const last = index === SLIDES.length - 1;

  const finish = async () => {
    // Уведомление об обрыве бесполезно без разрешения: спрашиваем сразу, пока человек здесь.
    await call('request_notification_permission').catch(() => undefined);
    await call('onboarding_mark_seen').catch(() => undefined);
    pop();
  };

  const connectNow = async () => {
    setBusy(true);
    setError(null);
    try {
      const saved = await call<string | null>('last_link').catch(() => null);
      let link = saved;
      if (!link) {
        const cached = await call<{ servers?: { link: string }[] }>('refresh').catch(() => null);
        link = cached?.servers?.[0]?.link ?? null;
      }
      if (!link) {
        setError('Нет доступных серверов. Выберите узел во вкладке «Серверы».');
        return;
      }
      await call<string>('connect', { link });
      await finish();
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e));
    } finally {
      setBusy(false);
    }
  };

  return (
    <Screen>
      <View style={{ paddingTop: 12 }}>
        <Text
          style={{ color: theme.muted, fontSize: 11, letterSpacing: 1.2, fontWeight: '700' }}>
          {index + 1} / {SLIDES.length}
        </Text>
        <Title>{slide.title}</Title>
      </View>

      <TunnelArt step={index} />

      <Card>
        <Text style={{ color: theme.text, fontSize: 13, lineHeight: 20, padding: 16 }}>
          {slide.body}
        </Text>
      </Card>

      <View style={{ flexDirection: 'row', gap: 4, justifyContent: 'center', marginTop: 16 }}>
        {SLIDES.map((item, dot) => (
          <View
            key={item.title}
            style={{
              width: dot === index ? 18 : 6,
              height: 6,
              borderRadius: 3,
              backgroundColor: dot === index ? theme.red : theme.line,
            }}
          />
        ))}
      </View>

      {error ? (
        <Text style={{ color: theme.red, fontSize: 13, textAlign: 'center', marginTop: 12 }}>
          {error}
        </Text>
      ) : null}

      {last ? (
        <PrimaryButton
          label={busy ? 'Подключаем…' : 'Подключить сейчас'}
          onPress={connectNow}
          disabled={busy}
          style={{ marginTop: 24 }}
        />
      ) : (
        <PrimaryButton
          label="Далее"
          onPress={() => setIndex(index + 1)}
          style={{ marginTop: 24 }}
        />
      )}
      {index > 0 ? (
        <PrimaryButton
          label="Назад"
          tone="ghost"
          onPress={() => setIndex(index - 1)}
          style={{ marginTop: 12 }}
        />
      ) : null}
      <Text
        onPress={finish}
        accessibilityRole="button"
        accessibilityLabel="Пропустить обучение"
        style={{ color: theme.muted, fontSize: 13, textAlign: 'center', marginTop: 16 }}>
        {last ? 'Закрыть' : 'Пропустить'}
      </Text>
    </Screen>
  );
}
