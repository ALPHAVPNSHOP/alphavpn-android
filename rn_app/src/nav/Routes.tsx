import React from 'react';
import { AccountScreen } from '../screens/AccountScreen';
import { LoginScreen } from '../screens/LoginScreen';
import { LogsScreen } from '../screens/LogsScreen';
import { OnboardingScreen } from '../screens/OnboardingScreen';
import { PlansScreen } from '../screens/PlansScreen';
import { SplitTunnelScreen } from '../screens/SplitTunnelScreen';
import { SupportScreen } from '../screens/SupportScreen';
import { Overlay, Route } from './index';
import { ScreenBoundary } from '../ui/ScreenBoundary';

function body(route: Route): React.JSX.Element {
  switch (route.name) {
    case 'account':
      return <AccountScreen />;
    case 'login':
      return <LoginScreen mode={route.mode} />;
    case 'plans':
      return <PlansScreen />;
    case 'split':
      return <SplitTunnelScreen />;
    case 'support':
      return <SupportScreen />;
    case 'logs':
      return <LogsScreen />;
    case 'onboarding':
      return <OnboardingScreen />;
  }
}

export function Routes({ stack }: { stack: Route[] }): React.JSX.Element | null {
  if (stack.length === 0) {
    return null;
  }
  const route = stack[stack.length - 1];
  return (
    <ScreenBoundary name={route.name} key={`${route.name}-${stack.length}`}>
      <Overlay route={route}>{body(route)}</Overlay>
    </ScreenBoundary>
  );
}
