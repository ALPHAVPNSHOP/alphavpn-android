import React, { useCallback, useEffect, useState } from 'react';
import { ScrollView, Text, View } from 'react-native';
import { call } from '../native';
import { maskSensitive } from '../diagnostics/mask';
import { useTheme } from '../theme/ThemeProvider';
import { Notice } from '../ui/field';
import { Card, PrimaryButton, Screen, Title } from '../ui/kit';

export function LogsScreen(): React.JSX.Element {
  const { theme } = useTheme();
  const [text, setText] = useState('Загружаем журнал…');
  const [error, setError] = useState<string | null>(null);

  const load = useCallback(async () => {
    try {
      // В поддержку журнал уходит текстом: адреса и ключи маскируем на месте.
      setText(maskSensitive(await call<string>('logs_get')));
      setError(null);
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e));
    }
  }, []);

  useEffect(() => {
    load();
  }, [load]);

  return (
    <Screen>
      <View style={{ paddingTop: 12 }}>
        <Title>Журнал</Title>
      </View>
      <Notice text={error} tone="error" />
      <Card style={{ marginTop: 16, padding: 16 }}>
        <ScrollView style={{ maxHeight: 460 }} nestedScrollEnabled>
          <Text selectable style={{ color: theme.text, fontSize: 11, lineHeight: 18 }}>
            {text}
          </Text>
        </ScrollView>
      </Card>
      <PrimaryButton label="Обновить" onPress={load} style={{ marginTop: 16 }} />
      <PrimaryButton
        label="Очистить журнал"
        tone="ghost"
        onPress={async () => {
          await call('logs_clear').catch(() => undefined);
          await load();
        }}
        style={{ marginTop: 12 }}
      />
    </Screen>
  );
}
