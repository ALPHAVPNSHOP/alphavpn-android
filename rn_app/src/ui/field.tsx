import React from 'react';
import { Text, TextInput, View } from 'react-native';
import { useTheme } from '../theme/ThemeProvider';

export function Field({
  label,
  value,
  onChangeText,
  placeholder,
  secure = false,
  keyboard = 'default',
  autoCapitalize = 'none',
}: {
  label: string;
  value: string;
  onChangeText: (next: string) => void;
  placeholder?: string;
  secure?: boolean;
  keyboard?: 'default' | 'email-address' | 'numeric';
  autoCapitalize?: 'none' | 'sentences';
}): React.JSX.Element {
  const { theme } = useTheme();
  return (
    <View style={{ marginTop: 14 }}>
      <Text
        style={{
          color: theme.muted,
          fontSize: 11,
          fontWeight: '600',
          letterSpacing: 0.9,
          textTransform: 'uppercase',
          marginBottom: 7,
        }}>
        {label}
      </Text>
      <TextInput
        value={value}
        onChangeText={onChangeText}
        placeholder={placeholder}
        placeholderTextColor={theme.muted}
        secureTextEntry={secure}
        keyboardType={keyboard}
        autoCapitalize={autoCapitalize}
        autoCorrect={false}
        style={{
          paddingVertical: 13,
          paddingHorizontal: 15,
          borderRadius: 12,
          borderWidth: 1,
          borderColor: theme.line,
          backgroundColor: theme.card,
          color: theme.text,
          fontSize: 14.5,
        }}
      />
    </View>
  );
}

export function Notice({
  text,
  tone = 'muted',
}: {
  text: string | null;
  tone?: 'muted' | 'error' | 'ok';
}): React.JSX.Element | null {
  const { theme } = useTheme();
  if (!text) {
    return null;
  }
  const color = tone === 'error' ? theme.red : tone === 'ok' ? '#6FBF9B' : theme.muted;
  return (
    <Text style={{ color, fontSize: 12.5, lineHeight: 18, marginTop: 12 }}>{text}</Text>
  );
}

export function Hint({ children }: { children: string }): React.JSX.Element {
  const { theme } = useTheme();
  return (
    <Text style={{ color: theme.muted, fontSize: 12, lineHeight: 17, marginTop: 12 }}>{children}</Text>
  );
}
