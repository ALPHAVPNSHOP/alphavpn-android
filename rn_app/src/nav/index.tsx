import React, { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState } from 'react';
import { Animated, Easing, Pressable, Text, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { useTheme } from '../theme/ThemeProvider';

export type LoginMode = 'login' | 'register';

export type Route =
  | { name: 'account' }
  | { name: 'login'; mode: LoginMode }
  | { name: 'plans' }
  | { name: 'split' }
  | { name: 'support' }
  | { name: 'logs' }
  | { name: 'onboarding' };

type NavValue = {
  stack: Route[];
  push: (route: Route) => void;
  pop: () => void;
  reset: () => void;
};

const NavContext = createContext<NavValue | null>(null);

export function NavProvider({ children }: { children: React.ReactNode }): React.JSX.Element {
  const [stack, setStack] = useState<Route[]>([]);

  const push = useCallback((route: Route) => setStack(current => [...current, route]), []);
  const pop = useCallback(() => setStack(current => current.slice(0, -1)), []);
  const reset = useCallback(() => setStack([]), []);
  const value = useMemo(() => ({ stack, push, pop, reset }), [stack, push, pop, reset]);

  return <NavContext.Provider value={value}>{children}</NavContext.Provider>;
}

export function useNav(): NavValue {
  const value = useContext(NavContext);
  if (!value) {
    throw new Error('useNav вызван вне NavProvider');
  }
  return value;
}

export type RouteTitle = (route: Route) => string;

export const routeTitle: RouteTitle = route => {
  switch (route.name) {
    case 'account':
      return 'Аккаунт';
    case 'login':
      return route.mode === 'register' ? 'Регистрация' : 'Вход';
    case 'plans':
      return 'Подписка';
    case 'split':
      return 'Через VPN';
    case 'support':
      return 'Поддержка';
    case 'logs':
      return 'Журнал';
    case 'onboarding':
      return 'Добро пожаловать';
  }
};

/** Полноэкранный раздел поверх вкладок: своя шапка с возвратом. */
export function Overlay({
  route,
  children,
}: {
  route: Route;
  children: React.ReactNode;
}): React.JSX.Element {
  const { theme } = useTheme();
  const insets = useSafeAreaInsets();
  const { pop } = useNav();
  const enter = useRef(new Animated.Value(0)).current;

  useEffect(() => {
    Animated.timing(enter, {
      toValue: 1,
      duration: 170,
      easing: Easing.out(Easing.quad),
      useNativeDriver: true,
    }).start();
  }, [enter]);

  return (
    <Animated.View
      style={{
        position: 'absolute',
        top: 0,
        left: 0,
        right: 0,
        bottom: 0,
        backgroundColor: theme.bg,
        paddingTop: insets.top,
        opacity: enter,
        transform: [
          { translateX: enter.interpolate({ inputRange: [0, 1], outputRange: [14, 0] }) },
        ],
      }}>
      <View
        style={{
          flexDirection: 'row',
          alignItems: 'center',
          gap: 12,
          paddingHorizontal: 16,
          paddingVertical: 12,
          borderBottomWidth: 1,
          borderBottomColor: theme.line,
        }}>
        <Pressable
          onPress={pop}
          hitSlop={12}
          accessibilityRole="button"
          accessibilityLabel="Назад"
          style={{ paddingVertical: 4, paddingRight: 4 }}>
          <Text style={{ color: theme.red, fontSize: 26, lineHeight: 24, fontWeight: '700' }}>‹</Text>
        </Pressable>
        <Text
          style={{
            color: theme.text,
            fontSize: 15,
            fontWeight: '700',
            letterSpacing: 0.4,
            textTransform: 'uppercase',
            flex: 1,
          }}
          numberOfLines={1}>
          {routeTitle(route)}
        </Text>
      </View>
      <View style={{ flex: 1 }}>{children}</View>
    </Animated.View>
  );
}
