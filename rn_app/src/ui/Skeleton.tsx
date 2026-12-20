import React, { useEffect, useRef } from 'react';
import { Animated, Easing, View } from 'react-native';
import { useTheme } from '../theme/ThemeProvider';

/** Плейсхолдер той же высоты, что и настоящая строка: контент не прыгает. */
export function Skeleton({
  height = 14,
  width = '100%',
}: {
  height?: number;
  width?: number | `${number}%`;
}): React.JSX.Element {
  const { theme } = useTheme();
  const shimmer = useRef(new Animated.Value(0)).current;

  useEffect(() => {
    const loop = Animated.loop(
      Animated.sequence([
        Animated.timing(shimmer, {
          toValue: 1,
          duration: 750,
          easing: Easing.inOut(Easing.quad),
          useNativeDriver: true,
        }),
        Animated.timing(shimmer, {
          toValue: 0,
          duration: 750,
          easing: Easing.inOut(Easing.quad),
          useNativeDriver: true,
        }),
      ]),
    );
    loop.start();
    return () => loop.stop();
  }, [shimmer]);

  return (
    <Animated.View
      style={{
        height,
        width,
        borderRadius: 8,
        backgroundColor: theme.card2,
        opacity: shimmer.interpolate({ inputRange: [0, 1], outputRange: [0.5, 1] }),
      }}
    />
  );
}

/** Скелетон списка: кружок и две строки — как у настоящей строки с иконкой. */
export function SkeletonRows({ count = 4 }: { count?: number }): React.JSX.Element {
  return (
    <View style={{ padding: 16, gap: 24 }}>
      {Array.from({ length: count }, (_, index) => (
        <View key={index} style={{ flexDirection: 'row', alignItems: 'center', gap: 12 }}>
          <Skeleton height={34} width={34} />
          <View style={{ flex: 1, gap: 8 }}>
            <Skeleton height={12} width="62%" />
            <Skeleton height={10} width="38%" />
          </View>
        </View>
      ))}
    </View>
  );
}
