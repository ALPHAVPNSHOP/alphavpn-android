import React, { useEffect, useState } from 'react';
import { Text, View } from 'react-native';
import { useNav } from '../nav';
import { call } from '../native';
import { useTheme } from '../theme/ThemeProvider';
import { RADIUS } from '../theme/theme';
import { Card, Icon, PrimaryButton, Screen, Title } from '../ui/kit';
import { TunnelArt, TunnelVariant } from './onboarding/TunnelArt';

type Step = {
  badge: string;
  title: string;
  bullets: string[];
  /** Дословное действие: что именно нажать, чтобы шаг выполнился. */
  press?: string;
  art: TunnelVariant;
};

const STEPS: Step[] = [
  {
    badge: 'Знакомство',
    title: 'VPN в одно нажатие',
    bullets: [
      'AlphaVPN пропускает весь трафик телефона через шифрованный туннель: сайты, приложения, мессенджеры.',
      'Настраивать ничего не нужно. Пробный доступ на 3 дня уже включён для этого устройства.',
    ],
    art: 'intro',
  },
  {
    badge: 'Шаг 1 из 3',
    title: 'Включите защиту',
    bullets: [
      'На главном экране нажмите круглую кнопку «Подключить» в центре.',
      'Android спросит разрешение на VPN — нажмите «ОК». Без него туннель не поднимется.',
      'Кнопка станет зелёной, а под ней пойдёт время сессии.',
    ],
    press: 'Круглая кнопка «Подключить» в центре главного экрана',
    art: 'button',
  },
  {
    badge: 'Шаг 2 из 3',
    title: 'Выберите страну',
    bullets: [
      'Внизу экрана откройте вкладку «Серверы».',
      'Нажмите страну — VPN сразу переключится на неё.',
      'Если выбирать не хочется, нажмите «Лучший»: мы замерим пинг и возьмём самый быстрый узел.',
    ],
    press: 'Вкладка «Серверы» внизу экрана, затем страна или «Лучший»',
    art: 'servers',
  },
  {
    badge: 'Шаг 3 из 3',
    title: 'Проверьте, что работает',
    bullets: [
      'На главной написано «Защищено», а под кнопкой идёт таймер — значит туннель поднят.',
      'Откройте любой сайт. Если он не грузится, вернитесь в «Серверы» и выберите другую страну.',
    ],
    press: 'Главный экран: надпись «Защищено» и таймер под кнопкой',
    art: 'check',
  },
  {
    badge: 'Если что-то не так',
    title: 'Что делать дальше',
    bullets: [
      'VPN выключился после смены сети — просто нажмите кнопку ещё раз.',
      'В «Настройках» включите Kill Switch и «Экономию батареи», иначе Android может выгрузить приложение в фоне.',
      'Пробные 3 дня закончатся — продлить можно в «Настройки → Купить или продлить».',
      'Эта инструкция всегда под рукой: «Настройки → Как подключиться».',
    ],
    art: 'shield',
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

  const step = STEPS[index];
  const last = index === STEPS.length - 1;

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
          {step.badge}
        </Text>
        <Title>{step.title}</Title>
      </View>

      <TunnelArt variant={step.art} />

      <Card>
        <View style={{ padding: 16, gap: 10 }}>
          {step.bullets.map(bullet => (
            <View key={bullet} style={{ flexDirection: 'row', gap: 10 }}>
              <View
                style={{
                  width: 5,
                  height: 5,
                  borderRadius: 3,
                  backgroundColor: theme.red,
                  marginTop: 7,
                }}
              />
              <Text style={{ flex: 1, color: theme.text, fontSize: 13, lineHeight: 20 }}>
                {bullet}
              </Text>
            </View>
          ))}
        </View>
      </Card>

      {step.press ? (
        <View
          style={{
            flexDirection: 'row',
            gap: 10,
            alignItems: 'flex-start',
            backgroundColor: theme.redSoft,
            borderRadius: RADIUS.row,
            padding: 12,
            marginTop: 12,
          }}>
          <Icon name="doc" color={theme.red} size={16} />
          <View style={{ flex: 1 }}>
            <Text
              style={{
                color: theme.red,
                fontSize: 10,
                fontWeight: '700',
                letterSpacing: 0.9,
                textTransform: 'uppercase',
              }}>
              Что нажать
            </Text>
            <Text style={{ color: theme.text, fontSize: 13, lineHeight: 19, marginTop: 2 }}>
              {step.press}
            </Text>
          </View>
        </View>
      ) : null}

      <View style={{ flexDirection: 'row', gap: 4, justifyContent: 'center', marginTop: 16 }}>
        {STEPS.map((item, dot) => (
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
        <>
          <PrimaryButton
            label={busy ? 'Подключаем…' : 'Подключить сейчас'}
            onPress={connectNow}
            disabled={busy}
            style={{ marginTop: 24 }}
          />
          <PrimaryButton
            label="Открыть главный экран"
            tone="ghost"
            onPress={finish}
            style={{ marginTop: 12 }}
          />
        </>
      ) : (
        <>
          <PrimaryButton
            label="Далее"
            onPress={() => setIndex(index + 1)}
            style={{ marginTop: 24 }}
          />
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
            Пропустить
          </Text>
        </>
      )}
    </Screen>
  );
}
