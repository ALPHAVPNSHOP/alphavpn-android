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
function Glyph({
  name,
  color,
}: {
  name: IconName;
  color: string;
}): React.JSX.Element {
  // Глиф рисуется в сетке 22 и масштабируется целиком: так все иконки
  // сохраняют одинаковые пропорции при любом запрошенном размере.
  const box = { width: 22, height: 22, alignItems: 'center', justifyContent: 'center' } as const;
  const stroke = { borderColor: color, borderWidth: 1.6 };
  const line = (width: number, height: number, extra: ViewStyle = {}) => ({
    position: 'absolute' as const,
    width,
    height,
    backgroundColor: color,
    borderRadius: height / 2,
    ...extra,
  });

  if (name === 'home') {
    return (
      <View style={box}>
        <View
          style={{
            position: 'absolute',
            top: 22 * 0.16,
            width: 22 * 0.52,
            height: 22 * 0.52,
            borderColor: color,
            borderWidth: 1.6,
            transform: [{ rotate: '45deg' }],
          }}
        />
        <View
          style={{
            position: 'absolute',
            bottom: 22 * 0.14,
            width: 22 * 0.62,
            height: 22 * 0.39,
            borderColor: color,
            borderWidth: 1.6,
            borderTopWidth: 0,
          }}
        />
      </View>
    );
  }
  if (name === 'globe') {
    const d = 19;
    return (
      <View style={box}>
        <View style={{ width: d, height: d, borderRadius: d / 2, borderColor: color, borderWidth: 1.6 }} />
        <View style={line(d, 1.6)} />
        <View
          style={{
            position: 'absolute',
            width: d * 0.44,
            height: d,
            borderRadius: d * 0.22,
            borderColor: color,
            borderWidth: 1.4,
          }}
        />
      </View>
    );
  }
  if (name === 'gear') {
    const teeth = [0, 45, 90, 135, 180, 225, 270, 315];
    return (
      <View style={box}>
        {teeth.map(angle => (
          <View
            key={angle}
            style={{
              position: 'absolute',
              width: 22 * 0.15,
              height: 22 * 0.3,
              borderRadius: 22 * 0.04,
              backgroundColor: color,
              transform: [{ rotate: `${angle}deg` }, { translateY: -22 * 0.33 }],
            }}
          />
        ))}
        <View
          style={{
            width: 22 * 0.6,
            height: 22 * 0.6,
            borderRadius: 22 * 0.3,
            borderColor: color,
            borderWidth: 1.6,
          }}
        />
      </View>
    );
  }
  if (name === 'gift') {
    const bodyTop = 22 * 0.34;
    return (
      <View style={box}>
        <View
          style={{
            position: 'absolute',
            top: bodyTop,
            width: 20,
            height: 22 - bodyTop - 1,
            borderColor: color,
            borderWidth: 1.6,
            borderRadius: 3,
          }}
        />
        <View style={line(20, 1.6, { top: bodyTop })} />
        <View style={{ position: 'absolute', top: bodyTop, width: 1.6, height: 22 - bodyTop - 1, backgroundColor: color }} />
        <View
          style={{
            position: 'absolute',
            top: 22 * 0.1,
            left: 22 * 0.16,
            width: 22 * 0.3,
            height: 22 * 0.22,
            borderColor: color,
            borderWidth: 1.4,
            borderRadius: 22 * 0.12,
          }}
        />
        <View
          style={{
            position: 'absolute',
            top: 22 * 0.1,
            right: 22 * 0.16,
            width: 22 * 0.3,
            height: 22 * 0.22,
            borderColor: color,
            borderWidth: 1.4,
            borderRadius: 22 * 0.12,
          }}
        />
      </View>
    );
  }
  if (name === 'shield') {
    return (
      <View style={box}>
        <View
          style={{
            width: 22 * 0.82,
            height: 22 * 0.94,
            borderColor: color,
            borderWidth: 1.6,
            borderTopLeftRadius: 22 * 0.42,
            borderTopRightRadius: 22 * 0.42,
            borderBottomLeftRadius: 22 * 0.34,
            borderBottomRightRadius: 22 * 0.34,
          }}
        />
        <View
          style={{
            position: 'absolute',
            width: 22 * 0.11,
            height: 22 * 0.2,
            borderColor: color,
            borderRightWidth: 1.6,
            borderBottomWidth: 1.6,
            transform: [{ rotate: '45deg' }],
            marginTop: -22 * 0.04,
          }}
        />
      </View>
    );
  }
  if (name === 'device') {
    return (
      <View style={box}>
        <View style={{ width: 22 * 0.62, height: 22, borderRadius: 3.5, borderColor: color, borderWidth: 1.6 }} />
        <View style={line(22 * 0.2, 1.6, { bottom: 22 * 0.12 })} />
      </View>
    );
  }
  if (name === 'doc') {
    return (
      <View style={box}>
        <View
          style={{
            width: 22 * 0.72,
            height: 22 * 0.92,
            borderRadius: 2.5,
            borderColor: color,
            borderWidth: 1.6,
          }}
        />
        {[0.32, 0.5, 0.68].map(top => (
          <View key={top} style={line(22 * (top === 0.68 ? 0.32 : 0.44), 1.6, { top: 22 * top })} />
        ))}
      </View>
    );
  }
  if (name === 'list') {
    return (
      <View style={box}>
        {[0.24, 0.48, 0.72].map(top => (
          <View
            key={top}
            style={{ position: 'absolute', top: 22 * top, width: 19, height: 1.6, backgroundColor: color }}
          />
        ))}
      </View>
    );
  }
  return (
    <View style={box}>
      <View style={[{ width: 18, height: 18, borderRadius: 5 }, stroke]} />
    </View>
  );
}

export function Icon({
  name,
  color,
  size = 24,
}: {
  name: IconName;
  color: string;
  size?: number;
}): React.JSX.Element {
  return (
    <View style={{ width: size, height: size, alignItems: 'center', justifyContent: 'center' }}>
      <View style={{ transform: [{ scale: size / 22 }] }}>
        <Glyph name={name} color={color} />
      </View>
    </View>
  );
}

export function Chevron({ color }: { color: string }): React.JSX.Element {
  return <Text style={{ color, fontSize: 26, lineHeight: 24, marginTop: -3 }}>›</Text>;
}

export function Screen({ children }: { children: React.ReactNode }): React.JSX.Element {
  return (
    <ScrollView
      style={{ flex: 1 }}
      contentContainerStyle={{ paddingHorizontal: 16, paddingBottom: 40, flexGrow: 1 }}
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
  const { theme, mode } = useTheme();
  // В светлой теме карточка почти сливается с фоном (1,1:1) — её держит тень.
  const lift =
    mode === 'light'
      ? {
          shadowColor: '#0b0b0f',
          shadowOpacity: 0.07,
          shadowRadius: 10,
          shadowOffset: { width: 0, height: 3 },
          elevation: 2,
        }
      : null;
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
        lift,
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
    gap: 12,
    paddingVertical: 16,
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
          <Text style={{ color: theme.muted, fontSize: 13, marginTop: 4, lineHeight: 18 }}>{subtitle}</Text>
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
    <View style={{ flexDirection: 'row', alignItems: 'center', gap: 12, marginTop: 24, marginBottom: 12 }}>
      <Text
        style={{
          color: theme.muted,
          fontSize: 11,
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
    fontSize: 26,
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
        fontSize: 11,
        fontWeight: '700',
        letterSpacing: 0.8,
        textTransform: 'uppercase',
        paddingHorizontal: 8,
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
  disabled = false,
}: {
  label: string;
  onPress?: () => void;
  tone?: 'red' | 'ghost' | 'white';
  style?: ViewStyle;
  disabled?: boolean;
}): React.JSX.Element {
  const { theme } = useTheme();
  const bg = tone === 'red' ? theme.red : tone === 'white' ? '#fff' : 'transparent';
  const color = tone === 'red' ? '#fff' : tone === 'white' ? '#111' : theme.text;
  return (
    <Pressable
      onPress={onPress}
      disabled={disabled}
      accessibilityRole="button"
      accessibilityLabel={label}
      accessibilityState={{ disabled, busy: disabled }}
      style={({ pressed }) => [
        {
          backgroundColor: bg,
          borderRadius: RADIUS.pill,
          paddingVertical: 16,
          alignItems: 'center',
          borderWidth: tone === 'ghost' ? 1 : 0,
          borderColor: theme.line,
          opacity: disabled ? 0.5 : pressed ? 0.75 : 1,
        },
        style,
      ]}>
      <Text
        style={{
          color,
          fontSize: 13,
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
        paddingHorizontal: 4,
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
