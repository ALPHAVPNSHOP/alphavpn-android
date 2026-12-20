import React from 'react';
import { Text } from 'react-native';
import { useTheme } from '../../theme/ThemeProvider';
import { Row, Tag } from '../../ui/kit';

export type Quest = {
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

type Props = {
  quest: Quest;
  last: boolean;
  busy: boolean;
  needsAccount: boolean;
  onRun: () => void;
  onLogin: () => void;
};

export const QuestRow = React.memo(function QuestRow({
  quest,
  last,
  busy,
  needsAccount,
  onRun,
  onLogin,
}: Props): React.JSX.Element {
  const { theme } = useTheme();
  const progress = quest.limit > 1 ? `${Math.min(quest.used, quest.limit)}/${quest.limit}` : null;
  const dailyLimit = !quest.available && /лимит/i.test(quest.reason);
  const done = !quest.available && /выполн/i.test(quest.reason);
  const subtitle = [
    quest.description,
    quest.reward_label,
    progress,
    !quest.available
      ? needsAccount
        ? 'доступно после входа в аккаунт'
        : dailyLimit
          ? null
          : quest.reason
      : null,
  ]
    .filter(Boolean)
    .join(' · ');

  return (
    <Row
      last={last}
      title={quest.title}
      subtitle={subtitle}
      trailing={
        quest.available ? (
          <Text
            onPress={busy ? undefined : onRun}
            accessibilityRole="button"
            accessibilityLabel={`${quest.id === 'ad' ? 'Смотреть ролик' : 'Выполнить'}: ${quest.title}`}
            style={{ color: theme.red, fontSize: 13, fontWeight: '700' }}>
            {busy ? '…' : quest.id === 'ad' ? 'смотреть' : 'выполнить'}
          </Text>
        ) : needsAccount ? (
          <Text
            onPress={onLogin}
            accessibilityRole="button"
            accessibilityLabel="Войти в аккаунт"
            style={{ color: theme.red, fontSize: 13, fontWeight: '700' }}>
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
});
