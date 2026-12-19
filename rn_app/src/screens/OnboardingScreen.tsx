import React, { useEffect, useState } from 'react';
import { Text, View } from 'react-native';
import { useNav } from '../nav';
import { call } from '../native';
import { useTheme } from '../theme/ThemeProvider';
import { Card, PrimaryButton, Screen, Title } from '../ui/kit';

const SLIDES: { title: string; body: string }[] = [
  {
    title: 'Один туннель для всего',
    body: 'AlphaVPN шифрует трафик телефона целиком: сайты, приложения и мессенджеры идут через один защищённый канал. Включается одной кнопкой на главном экране.',
  },
  {
    title: 'Серверы из вашей подписки',
    body: 'Во вкладке «Серверы» только ваши узлы. Нажмите на узел — туннель переключится на него. Звёздочка закрепляет любимый сервер наверху.',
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

  useEffect(() => {
    call('onboarding_mark_seen').catch(() => undefined);
  }, []);

  const slide = SLIDES[index];
  const last = index === SLIDES.length - 1;

  const finish = async () => {
    await call('onboarding_mark_seen').catch(() => undefined);
    pop();
  };

  return (
    <Screen>
      <View style={{ paddingTop: 10 }}>
        <Text style={{ color: theme.muted, fontSize: 11.5, letterSpacing: 1.2, fontWeight: '700' }}>
          {index + 1} / {SLIDES.length}
        </Text>
        <Title>{slide.title}</Title>
      </View>

      <Card style={{ marginTop: 16 }}>
        <Text style={{ color: theme.text, fontSize: 13.5, lineHeight: 20, padding: 16 }}>
          {slide.body}
        </Text>
      </Card>

      <PrimaryButton
        label={last ? 'Начать' : 'Далее'}
        onPress={() => (last ? finish() : setIndex(index + 1))}
        style={{ marginTop: 20 }}
      />
      {index > 0 ? (
        <PrimaryButton
          label="Назад"
          tone="ghost"
          onPress={() => setIndex(index - 1)}
          style={{ marginTop: 10 }}
        />
      ) : null}
      {!last ? (
        <Text
          onPress={finish}
          style={{ color: theme.muted, fontSize: 12.5, textAlign: 'center', marginTop: 14 }}>
          Пропустить
        </Text>
      ) : null}
    </Screen>
  );
}
