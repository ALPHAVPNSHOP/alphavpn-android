module.exports = {
  preset: '@react-native/jest-preset',
  // CI-машина медленнее: полный обход кнопок не укладывался в стандартные 5 секунд.
  testTimeout: 20000,
};
