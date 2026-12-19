import React from 'react';
import { ScrollView, Text, View } from 'react-native';
import { call } from '../native';
import { useTheme } from '../theme/ThemeProvider';

/**
 * Раздел падает сам, а не весь клиент: текст ошибки видно на месте,
 * вкладки продолжают работать, а стек уходит в Download/alphavpn-crash.txt.
 */
export class ScreenBoundary extends React.Component<
  { name: string; children: React.ReactNode },
  { error: unknown }
> {
  state: { error: unknown } = { error: null };

  static getDerivedStateFromError(error: unknown): { error: unknown } {
    return { error };
  }

  componentDidCatch(error: unknown): void {
    const text = String((error as Error)?.stack ?? (error as Error)?.message ?? error);
    call('boot_fail', { message: `[${this.props.name}] ${text}` }).catch(() => undefined);
  }

  reset = (): void => this.setState({ error: null });

  render(): React.ReactNode {
    if (this.state.error) {
      return <ErrorCard name={this.props.name} error={this.state.error} onRetry={this.reset} />;
    }
    return this.props.children;
  }
}

function ErrorCard({
  name,
  error,
  onRetry,
}: {
  name: string;
  error: unknown;
  onRetry: () => void;
}): React.JSX.Element {
  const { theme } = useTheme();
  const text = String((error as Error)?.stack ?? (error as Error)?.message ?? error);
  return (
    <View style={{ flex: 1, paddingHorizontal: 16, paddingTop: 24 }}>
      <Text style={{ color: theme.red, fontSize: 15, fontWeight: '700', marginBottom: 8 }}>
        Раздел «{name}» не открылся
      </Text>
      <Text style={{ color: theme.muted, fontSize: 12, marginBottom: 10 }}>
        Причина записана в Download/alphavpn-crash.txt — пришлите файл разработчику.
      </Text>
      <ScrollView style={{ flex: 1 }}>
        <Text selectable style={{ color: theme.text, fontSize: 11, lineHeight: 16 }}>
          {text}
        </Text>
      </ScrollView>
      <Text
        onPress={onRetry}
        style={{
          color: theme.text,
          fontSize: 13,
          fontWeight: '700',
          textAlign: 'center',
          paddingVertical: 14,
          marginBottom: 16,
          borderRadius: 12,
          borderWidth: 1,
          borderColor: theme.line,
          textTransform: 'uppercase',
        }}>
        Попробовать снова
      </Text>
    </View>
  );
}
