/**
 * @format
 */

import React from 'react';
import { AppRegistry } from 'react-native';
import { call } from './src/native';
import { FatalScreen } from './src/diagnostics/FatalScreen';
import { name as appName } from './app.json';

// Падение JS до первого экрана иначе не видно: пишем его туда же, куда и нативные стеки.
const previousHandler = global.ErrorUtils?.getGlobalHandler?.();
global.ErrorUtils?.setGlobalHandler?.((error, isFatal) => {
  call('boot_fail', { message: String(error?.stack ?? error) }).catch(() => undefined);
  previousHandler?.(error, isFatal);
});

class Root extends React.Component {
  state = { error: null };

  static getDerivedStateFromError(error) {
    return { error };
  }

  componentDidMount() {
    call('boot_ok').catch(() => undefined);
  }

  render() {
    if (this.state.error) {
      return <FatalScreen error={this.state.error} />;
    }
    // Импорт внутри render: ошибка в самом модуле тоже попадает в границу ошибок.
    let App;
    try {
      App = require('./App').default;
    } catch (error) {
      return <FatalScreen error={error} />;
    }
    return <App />;
  }
}

AppRegistry.registerComponent(appName, () => Root);
