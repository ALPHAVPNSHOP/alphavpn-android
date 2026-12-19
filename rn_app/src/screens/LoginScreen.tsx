import React, { useCallback, useRef, useState } from 'react';
import { AppState, Text, View } from 'react-native';
import { useAccount } from '../data/account';
import { useNav } from '../nav';
import { call } from '../native';
import { useTheme } from '../theme/ThemeProvider';
import { Field, Hint, Notice } from '../ui/field';
import { Card, PrimaryButton, Screen, SectionTitle, Title } from '../ui/kit';

export function LoginScreen({ mode: initialMode }: { mode: 'login' | 'register' }): React.JSX.Element {
  const { theme } = useTheme();
  const { pop, push } = useNav();
  const { reload } = useAccount();

  const [mode, setMode] = useState<'login' | 'register'>(initialMode);
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [awaitingVerification, setAwaitingVerification] = useState(false);
  const stopWatch = useRef<null | (() => void)>(null);

  const run = useCallback(
    async (action: () => Promise<void>) => {
      setBusy(true);
      setError(null);
      setNotice(null);
      try {
        await action();
      } catch (e) {
        setError(e instanceof Error ? e.message : String(e));
      } finally {
        setBusy(false);
      }
    },
    [],
  );

  const signIn = () =>
    run(async () => {
      await call('login', { email: email.trim(), password });
      await reload(true);
      pop();
    });

  const signUp = () =>
    run(async () => {
      await call('register', { email: email.trim(), password });
      setAwaitingVerification(true);
      setNotice(
        `Мы отправили письмо на ${email.trim()}. Подтвердите адрес по ссылке, затем войдите с этим паролем.`,
      );
      stopWatch.current?.();
      const listener = AppState.addEventListener('change', async state => {
        if (state !== 'active') {
          return;
        }
        try {
          if (await call<boolean>('verification_link')) {
            listener.remove();
            setAwaitingVerification(false);
            setNotice('Почта подтверждена. Теперь можно войти.');
          }
        } catch {
          // ссылка ещё не открывалась
        }
      });
      stopWatch.current = () => listener.remove();
    });

  React.useEffect(() => () => stopWatch.current?.(), []);

  const forgot = () =>
    run(async () => {
      await call('forgot_password', { email: email.trim() });
      setNotice(`Если ${email.trim()} зарегистрирован, на него придёт письмо со ссылкой для сброса пароля.`);
    });

  return (
    <Screen>
      <View style={{ paddingTop: 10 }}>
        <Title>{mode === 'login' ? 'Вход' : 'Регистрация'}</Title>
      </View>

      <Field
        label="Email"
        value={email}
        onChangeText={setEmail}
        placeholder="you@example.com"
        keyboard="email-address"
      />
      <Field
        label="Пароль"
        value={password}
        onChangeText={setPassword}
        placeholder="от 10 символов"
        secure
      />

      <Notice text={notice} tone="ok" />
      <Notice text={error} tone="error" />

      <PrimaryButton
        label={busy ? 'Подождите…' : mode === 'login' ? 'Войти' : 'Зарегистрироваться'}
        onPress={busy ? undefined : mode === 'login' ? signIn : signUp}
        style={{ marginTop: 20 }}
      />

      {mode === 'login' ? (
        <PrimaryButton label="Забыли пароль?" tone="ghost" onPress={forgot} style={{ marginTop: 10 }} />
      ) : null}

      <Card style={{ marginTop: 18 }}>
        <Text
          onPress={() => {
            setMode(mode === 'login' ? 'register' : 'login');
            setError(null);
            setNotice(null);
          }}
          style={{
            paddingVertical: 16,
            textAlign: 'center',
            color: theme.text,
            fontSize: 13,
            fontWeight: '600',
          }}>
          {mode === 'login' ? 'Нет аккаунта? Зарегистрироваться' : 'Уже есть аккаунт? Войти'}
        </Text>
      </Card>

      {awaitingVerification ? (
        <PrimaryButton
          label="Я подтвердил — войти"
          tone="ghost"
          onPress={() => {
            setMode('login');
            signIn();
          }}
          style={{ marginTop: 12 }}
        />
      ) : null}

      <SectionTitle>Зачем аккаунт</SectionTitle>
      <Text style={{ color: theme.muted, fontSize: 12.5, lineHeight: 18 }}>
        Подписка, продление, устройства и обращения привязаны к аккаунту. Без него доступен только
        пробный период на одном устройстве.
      </Text>
      <Hint>Регистрация требует подтверждения почты — иначе вход не сработает.</Hint>
      <Text
        onPress={() => push({ name: 'plans' })}
        style={{ color: theme.red, fontSize: 12.5, fontWeight: '700', marginTop: 16 }}>
        Посмотреть тарифы
      </Text>
    </Screen>
  );
}
