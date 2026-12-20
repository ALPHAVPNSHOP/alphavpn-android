import React from 'react';
import { Text, View } from 'react-native';
import { useTheme } from '../theme/ThemeProvider';
import { Icon, IconName, PrimaryButton } from './kit';

/** Пустой экран объясняет, что произошло, и сразу даёт выход — без тупика. */
export function EmptyState({
  icon = 'globe',
  title,
  body,
  actionLabel,
  onAction,
}: {
  icon?: IconName;
  title: string;
  body: string;
  actionLabel?: string;
  onAction?: () => void;
}): React.JSX.Element {
  const { theme } = useTheme();
  return (
    <View style={{ padding: 24, alignItems: 'center' }}>
      <View
        style={{
          width: 56,
          height: 56,
          borderRadius: 28,
          backgroundColor: theme.card2,
          alignItems: 'center',
          justifyContent: 'center',
        }}>
        <Icon name={icon} color={theme.muted} size={26} />
      </View>
      <Text
        style={{
          color: theme.text,
          fontSize: 15,
          fontWeight: '600',
          textAlign: 'center',
          marginTop: 16,
        }}>
        {title}
      </Text>
      <Text
        style={{
          color: theme.muted,
          fontSize: 13,
          lineHeight: 18,
          textAlign: 'center',
          marginTop: 8,
        }}>
        {body}
      </Text>
      {actionLabel && onAction ? (
        <PrimaryButton
          label={actionLabel}
          tone="ghost"
          onPress={onAction}
          style={{ marginTop: 16, alignSelf: 'stretch' }}
        />
      ) : null}
    </View>
  );
}
