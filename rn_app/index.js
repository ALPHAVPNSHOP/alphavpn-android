/**
 * @format
 */

import React from 'react';
import { AppRegistry } from 'react-native';
import App from './App';
import { FatalScreen } from './src/diagnostics/FatalScreen';
import { name as appName } from './app.json';

/** Ловит падение на первом рендере: иначе приложение просто закрывается без следа. */
class Root extends React.Component {
  state = { error: null };

  static getDerivedStateFromError(error) {
    return { error };
  }

  render() {
    return this.state.error ? <FatalScreen error={this.state.error} /> : <App />;
  }
}

AppRegistry.registerComponent(appName, () => Root);
