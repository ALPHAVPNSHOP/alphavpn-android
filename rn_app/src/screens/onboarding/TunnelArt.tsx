import React, { useEffect, useRef } from 'react';
import { Animated, Easing, Text, View } from 'react-native';
import { useTheme } from '../../theme/ThemeProvider';
import { Icon } from '../../ui/kit';

export type TunnelVariant = 'intro' | 'button' | 'servers' | 'check' | 'shield';

/**
 * Схема к шагу обучения. Рисуется примитивами, без картинок: весит ничего,
 * перекрашивается вместе с темой и не мылится на больших экранах.
 */
export function TunnelArt({ variant }: { variant: TunnelVariant }): React.JSX.Element {
  const { theme } = useTheme();
  const fade = useRef(new Animated.Value(0)).current;

  useEffect(() => {
    fade.setValue(0);
    Animated.timing(fade, {
      toValue: 1,
      duration: 260,
      easing: Easing.out(Easing.quad),
      useNativeDriver: true,
    }).start();
  }, [fade, variant]);

  const dashed = {
    width: 34,
    borderTopWidth: 2,
    borderStyle: 'dashed' as const,
    borderColor: theme.dim,
  };
  const pill = (label: string, color: string, background: string) => (
    <View
      style={{
        paddingHorizontal: 12,
        paddingVertical: 4,
        borderRadius: 6,
        backgroundColor: background,
      }}>
      <Text style={{ color, fontSize: 11, fontWeight: '700', letterSpacing: 0.6 }}>{label}</Text>
    </View>
  );
  const node = (active: boolean, width: number) => (
    <View
      key={width}
      style={{
        width,
        height: 12,
        borderRadius: 4,
        borderWidth: active ? 2 : 1,
        borderColor: active ? theme.red : theme.line,
        backgroundColor: active ? theme.redSoft : theme.card2,
      }}
    />
  );

  return (
    <Animated.View
      style={{
        height: 108,
        alignItems: 'center',
        justifyContent: 'center',
        flexDirection: 'row',
        gap: 16,
        opacity: fade,
        transform: [
          { translateY: fade.interpolate({ inputRange: [0, 1], outputRange: [8, 0] }) },
        ],
      }}>
      {variant === 'intro' ? (
        <>
          <View
            style={{
              width: 36,
              height: 62,
              borderRadius: 10,
              borderWidth: 2,
              borderColor: theme.text,
              padding: 8,
              gap: 4,
              justifyContent: 'center',
            }}>
            <View style={{ height: 3, borderRadius: 2, backgroundColor: theme.text }} />
            <View
              style={{ height: 3, width: '65%', borderRadius: 2, backgroundColor: theme.muted }}
            />
            <View
              style={{ height: 3, width: '45%', borderRadius: 2, backgroundColor: theme.muted }}
            />
          </View>
          <View style={dashed} />
          <View
            style={{
              width: 52,
              height: 52,
              borderRadius: 26,
              backgroundColor: theme.card2,
              alignItems: 'center',
              justifyContent: 'center',
            }}>
            <Icon name="globe" color={theme.red} size={28} />
          </View>
        </>
      ) : null}

      {variant === 'button' ? (
        <View style={{ alignItems: 'center', gap: 10 }}>
          <View
            style={{
              width: 78,
              height: 78,
              borderRadius: 39,
              borderWidth: 3,
              borderColor: theme.red,
              backgroundColor: theme.redSoft,
              alignItems: 'center',
              justifyContent: 'center',
            }}>
            <Icon name="shield" color={theme.red} size={30} />
          </View>
          {pill('ПОДКЛЮЧИТЬ', theme.text, theme.card2)}
        </View>
      ) : null}

      {variant === 'servers' ? (
        <View style={{ gap: 8 }}>
          {node(false, 96)}
          {node(true, 120)}
          {node(false, 84)}
        </View>
      ) : null}

      {variant === 'check' ? (
        <View style={{ alignItems: 'center', gap: 10 }}>
          <View
            style={{
              width: 78,
              height: 78,
              borderRadius: 39,
              borderWidth: 3,
              borderColor: theme.ok,
              backgroundColor: theme.okSoft,
              alignItems: 'center',
              justifyContent: 'center',
            }}>
            <Icon name="shield" color={theme.ok} size={30} />
          </View>
          {pill('ЗАЩИЩЕНО', theme.ok, theme.okSoft)}
        </View>
      ) : null}

      {variant === 'shield' ? (
        <>
          <View
            style={{
              width: 56,
              height: 56,
              borderRadius: 28,
              backgroundColor: theme.redSoft,
              alignItems: 'center',
              justifyContent: 'center',
            }}>
            <Icon name="shield" color={theme.red} size={28} />
          </View>
          <View style={{ gap: 8 }}>
            <View style={[dashed, { width: 44 }]} />
            {pill('KILL SWITCH', theme.muted, theme.card2)}
          </View>
        </>
      ) : null}
    </Animated.View>
  );
}
