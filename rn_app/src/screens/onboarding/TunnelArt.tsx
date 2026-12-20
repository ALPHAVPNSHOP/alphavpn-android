import React, { useEffect, useRef } from 'react';
import { Animated, Easing, Text, View } from 'react-native';
import { useTheme } from '../../theme/ThemeProvider';
import { Icon } from '../../ui/kit';

/**
 * Схема к слайду обучения. Рисуется примитивами, без картинок: весит ничего,
 * перекрашивается вместе с темой и не мылится на больших экранах.
 */
export function TunnelArt({ step }: { step: number }): React.JSX.Element {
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
  }, [fade, step]);

  const dashed = {
    width: 34,
    borderTopWidth: 2,
    borderStyle: 'dashed' as const,
    borderColor: theme.dim,
  };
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
      {step === 0 ? (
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

      {step === 1 ? (
        <View style={{ gap: 8 }}>
          {node(false, 96)}
          {node(true, 120)}
          {node(false, 84)}
        </View>
      ) : null}

      {step === 2 ? (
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
            <View
              style={{
                paddingHorizontal: 12,
                paddingVertical: 4,
                borderRadius: 6,
                backgroundColor: theme.card2,
              }}>
              <Text style={{ color: theme.muted, fontSize: 11, fontWeight: '700' }}>
                KILL SWITCH
              </Text>
            </View>
          </View>
        </>
      ) : null}

      {step === 3 ? (
        <>
          <View
            style={{
              width: 56,
              height: 56,
              borderRadius: 28,
              backgroundColor: theme.card2,
              alignItems: 'center',
              justifyContent: 'center',
            }}>
            <Icon name="gift" color={theme.red} size={28} />
          </View>
          <View
            style={{
              paddingHorizontal: 12,
              paddingVertical: 4,
              borderRadius: 6,
              backgroundColor: theme.redSoft,
            }}>
            <Text style={{ color: theme.red, fontSize: 11, fontWeight: '700' }}>+3 ДНЯ</Text>
          </View>
        </>
      ) : null}
    </Animated.View>
  );
}
