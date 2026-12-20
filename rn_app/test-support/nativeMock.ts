/** Подменный мост для тестов: ответы задаются из самого теста. */
export type MockState = {
  answers: Record<string, unknown>;
  events: ((payload: Record<string, unknown>) => void)[];
};

export const state: MockState = { answers: {}, events: [] };

export const mock = {
  EVENT_NAME: 'alphavpnEvent',
  call: jest.fn((method: string) => Promise.resolve(state.answers[method] ?? null)),
  onEvent: (handler: (payload: Record<string, unknown>) => void) => {
    state.events.push(handler);
    return () => {
      const index = state.events.indexOf(handler);
      if (index >= 0) {
        state.events.splice(index, 1);
      }
    };
  },
  __state: state,
};
