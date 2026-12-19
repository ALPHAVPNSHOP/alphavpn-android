import React from 'react';
import { ScrollView, Text, View } from 'react-native';

/**
 * Экран на случай падения JS до первого рендера темы: намеренно без темы,
 * шрифтов и нативных модулей, чтобы показать ошибку, а не закрыться.
 */
export function FatalScreen({ error }: { error: unknown }): React.JSX.Element {
  const text = String(
    (error as Error)?.stack ?? (error as Error)?.message ?? error ?? 'Неизвестная ошибка',
  );
  return (
    <View style={{ flex: 1, backgroundColor: '#0B0B0D', paddingTop: 48, paddingHorizontal: 16 }}>
      <Text style={{ color: '#FF4D4D', fontSize: 16, fontWeight: '700', marginBottom: 12 }}>
        AlphaVPN не запустилось
      </Text>
      <Text style={{ color: '#B9B9C0', fontSize: 12, marginBottom: 12 }}>
        Покажите этот текст разработчику — по нему видно причину.
      </Text>
      <ScrollView style={{ flex: 1 }}>
        <Text style={{ color: '#EAEAEF', fontSize: 11, lineHeight: 16 }} selectable>
          {text}
        </Text>
      </ScrollView>
    </View>
  );
}
