import React from 'react';
import {
  Pressable,
  ScrollView,
  StyleSheet,
  Text,
  TextStyle,
  View,
  ViewStyle,
} from 'react-native';
import { useTheme } from '../theme/ThemeProvider';
import { DISPLAY_FONT, RADIUS } from '../theme/theme';

export type IconName = 'home' | 'globe' | 'gift' | 'gear' | 'shield' | 'list' | 'device' | 'doc';

/** Иконки собраны из простых фигур: минимальный набор без лишних зависимостей. */
export function Icon({
  name,
  color,
  size = 22,
}: {
  name: IconName;
  color: string;
  size?: number;
}): React.JSX.Element {
  const box = { width: size, height: size, alignItems: 'center', justifyContent: 'center' } as const;
  const stroke = { borderColor: color, borderWidth: 1.6 };

  if (name === 'home') {
    return (
      <View style={box}>
        <View
          style={{
            position: 'absolute',
            top: size * 0.16,
            width: size * 0.52,
            height: size * 0.52,
            borderColor: color,
            borderWidth: 1.6,
            transform: [{ rotate: '45deg' }],
          }}
        />
        <View
          style={{
            position: 'absolute',
            bottom: size * 0.14,
            width: size * 0.62,
            height: size * 0.39,
            borderColor: color,
            borderWidth: 1.6,
            borderTopWidth: 0,
          }}
        />
      </View>
    );
  }
  if (name === 'globe') {
    return (
      <View style={box}>
        <View style={[{ width: size - 3, height: size - 3, borderRadius: (size - 3) / 2 }, stroke]} />
        <View style={{ position: 'absolute', width: size - 3, height: 1.6, backgroundColor: color }} />
      </View>
    );
  }
  if (name === 'gear') {
    return (
      <View style={box}>
        <View style={[{ width: size - 3, height: size - 3, borderRadius: (size - 3) / 2 }, stroke]} />
        <View
          style={{
            position: 'absolute',
            width: size / 3.4,
            height: size / 3.4,
            borderRadius: size / 6.8,
            backgroundColor: color,
          }}
        />
      </View>
    );
  }
  if (name === 'gift') {
    return (
      <View style={box}>
        <View style={[{ width: size - 2, height: size - 5, borderRadius: 3, marginTop: 3 }, stroke]} />
        <View
          style={{ position: 'absolute', width: size - 2, height: 1.6, backgroundColor: color, top: size * 0.42 }}
        />
        <View style={{ position: 'absolute', width: 1.6, height: size - 5, backgroundColor: color, top: 3 }} />
      </View>
    );
  }
  if (name === 'shield') {
    return (
      <View style={box}>
        <View style={[{ width: size - 4, height: size - 4, borderRadius: (size - 4) / 2.6 }, stroke]} />
        <View
          style={{
            position: 'absolute',
            width: size / 4,
            height: 1.6,
            backgroundColor: color,
            transform: [{ rotate: '45deg' }],
          }}
        />
      </View>
    );
  }
  if (name === 'device') {
    return (
      <View style={box}>
        <View style={[{ width: size - 8, height: size - 2, borderRadius: 3 }, stroke]} />
        <View style={{ position: 'absolute', width: 4, height: 1.6, backgroundColor: color, bottom: 4 }} />
      </View>
    );
  }
  if (name === 'doc') {
    return (
      <View style={box}>
        <View style={[{ width: size - 6, height: size - 2, borderRadius: 3 }, stroke]} />
        <View
          style={{ position: 'absolute', width: size / 2.4, height: 1.6, backgroundColor: color, top: size * 0.42 }}
        />
      </View>
    );
  }
  if (name === 'list') {
    return (
      <View style={box}>
        {[0.24, 0.48, 0.72].map(top => (
          <View
            key={top}
            style={{ position: 'absolute', top: size * top, width: size - 3, height: 1.6, backgroundColor: color }}
          />
        ))}
      </View>
    );
  }
  return (
    <View style={box}>
      <View style={[{ width: size - 4, height: size - 4, borderRadius: 5 }, stroke]} />
    </View>
  );
}

export function Chevron({ color }: { color: string }): React.JSX.Element {
  return <Text style={{ color, fontSize: 24, lineHeight: 24, marginTop: -3 }}>›</Text>;
}

export function Screen({ children }: { children: React.ReactNode }): React.JSX.Element {
  return (
    <ScrollView
      style={{ flex: 1 }}
      contentContainerStyle={{ paddingHorizontal: 16, paddingBottom: 24, flexGrow: 1 }}
      showsVerticalScrollIndicator={false}
      keyboardShouldPersistTaps="handled">
      {children}
    </ScrollView>
  );
}

export function Card({
  children,
  style,
}: {
  children: React.ReactNode;
  style?: ViewStyle;
}): React.JSX.Element {
  const { theme } = useTheme();
  return (
    <View
      style={[
        {
          backgroundColor: theme.card,
          borderRadius: RADIUS.card,
          borderWidth: StyleSheet.hairlineWidth * 2,
          borderColor: theme.line,
          overflow: 'hidden',
        },
        style,
      ]}>
      {children}
    </View>
  );
}

export function Row({
  title,
  subtitle,
  icon,
  leading,
  trailing,
  onPress,
  last = false,
}: {
  title: string;
  subtitle?: string;
  icon?: IconName;
  leading?: React.ReactNode;
  trailing?: React.ReactNode;
  onPress?: () => void;
  last?: boolean;
}): React.JSX.Element {
  const { theme } = useTheme();
  const shell: ViewStyle = {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 13,
    paddingVertical: 15,
    paddingHorizontal: 16,
    borderBottomWidth: last ? 0 : StyleSheet.hairlineWidth * 2,
    borderBottomColor: theme.line,
  };

  const body = (
    <>
      {leading ?? (icon ? <Icon name={icon} color={theme.text} /> : null)}
      <View style={{ flex: 1, minWidth: 0 }}>
        <Text style={{ color: theme.text, fontSize: 15, fontWeight: '600' }}>{title}</Text>
        {subtitle ? (
          <Text style={{ color: theme.muted, fontSize: 12.5, marginTop: 3, lineHeight: 17 }}>{subtitle}</Text>
        ) : null}
      </View>
      {trailing !== undefined ? trailing : <Chevron color={theme.dim} />}
    </>
  );

  if (!onPress) {
    return <View style={shell}>{body}</View>;
  }
  return (
    <Pressable onPress={onPress} style={({ pressed }) => [shell, { opacity: pressed ? 0.6 : 1 }]}>
      {body}
    </Pressable>
  );
}

export function SectionTitle({ children }: { children: string }): React.JSX.Element {
  const { theme } = useTheme();
  return (
    <View style={{ flexDirection: 'row', alignItems: 'center', gap: 10, marginTop: 22, marginBottom: 12 }}>
      <Text
        style={{
          color: theme.muted,
          fontSize: 11.5,
          letterSpacing: 0.9,
          textTransform: 'uppercase',
          fontWeight: '600',
        }}>
        {children}
      </Text>
      <View style={{ flex: 1, height: 1, backgroundColor: theme.line }} />
    </View>
  );
}

export function Title({ children }: { children: string }): React.JSX.Element {
  const { theme } = useTheme();
  const style: TextStyle = {
    color: theme.text,
    fontFamily: DISPLAY_FONT,
    fontSize: 30,
    lineHeight: 34,
    fontWeight: '700',
    letterSpacing: 0.6,
    textTransform: 'uppercase',
  };
  return <Text style={style}>{children}</Text>;
}

export function Tag({
  label,
  tone = 'red',
}: {
  label: string;
  tone?: 'red' | 'grey';
}): React.JSX.Element {
  const { theme } = useTheme();
  return (
    <Text
      style={{
        alignSelf: 'flex-start',
        backgroundColor: tone === 'red' ? theme.red : theme.card2,
        color: tone === 'red' ? '#fff' : theme.muted,
        fontSize: 10.5,
        fontWeight: '700',
        letterSpacing: 0.8,
        textTransform: 'uppercase',
        paddingHorizontal: 9,
        paddingVertical: 4,
        borderRadius: RADIUS.tag,
        overflow: 'hidden',
      }}>
      {label}
    </Text>
  );
}

export function PrimaryButton({
  label,
  onPress,
  tone = 'red',
  style,
}: {
  label: string;
  onPress?: () => void;
  tone?: 'red' | 'ghost' | 'white';
  style?: ViewStyle;
}): React.JSX.Element {
  const { theme } = useTheme();
  const bg = tone === 'red' ? theme.red : tone === 'white' ? '#fff' : 'transparent';
  const color = tone === 'red' ? '#fff' : tone === 'white' ? '#111' : theme.text;
  return (
    <Pressable
      onPress={onPress}
      style={({ pressed }) => [
        {
          backgroundColor: bg,
          borderRadius: RADIUS.pill,
          paddingVertical: 14,
          alignItems: 'center',
          borderWidth: tone === 'ghost' ? 1 : 0,
          borderColor: theme.line,
          opacity: pressed ? 0.75 : 1,
        },
        style,
      ]}>
      <Text
        style={{
          color,
          fontSize: 13.5,
          fontWeight: '700',
          letterSpacing: 0.8,
          textTransform: 'uppercase',
        }}>
        {label}
      </Text>
    </Pressable>
  );
}

export function Toggle({
  value,
  onChange,
}: {
  value: boolean;
  onChange: (next: boolean) => void;
}): React.JSX.Element {
  const { theme } = useTheme();
  return (
    <Pressable
      accessibilityRole="switch"
      accessibilityState={{ checked: value }}
      onPress={() => onChange(!value)}
      style={{
        width: 46,
        height: 27,
        borderRadius: 14,
        backgroundColor: value ? theme.red : theme.track,
        justifyContent: 'center',
        paddingHorizontal: 3,
      }}>
      <View
        style={{
          width: 21,
          height: 21,
          borderRadius: 11,
          backgroundColor: '#fff',
          alignSelf: value ? 'flex-end' : 'flex-start',
        }}
      />
    </Pressable>
  );
}

export function Bar({ value }: { value: number }): React.JSX.Element {
  const { theme } = useTheme();
  const share = Number.isFinite(value) ? Math.max(0, Math.min(1, value)) : 0;
  return (
    <View style={{ height: 3, borderRadius: 2, backgroundColor: theme.track, overflow: 'hidden' }}>
      <View
        style={{
          width: `${share * 100}%`,
          height: '100%',
          backgroundColor: theme.red,
        }}
      />
    </View>
  );
}
