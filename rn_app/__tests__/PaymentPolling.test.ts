import { startPaymentPolling } from '../src/data/paymentPolling';

beforeEach(() => jest.useFakeTimers());
afterEach(() => jest.useRealTimers());

test('deadline expires after repeated network errors', async () => {
  const check = jest.fn(async () => { throw new Error('offline'); });
  const onSettled = jest.fn();
  const onTimeout = jest.fn();
  startPaymentPolling({ check, onSettled, onTimeout });
  await jest.advanceTimersByTimeAsync(180000);
  expect(onTimeout).toHaveBeenCalledTimes(1);
  expect(onSettled).not.toHaveBeenCalled();
  const calls = check.mock.calls.length;
  await jest.advanceTimersByTimeAsync(30000);
  expect(check).toHaveBeenCalledTimes(calls);
});

test('hung request does not overlap or settle after timeout', async () => {
  let resolve!: (value: string) => void;
  const check = jest.fn(() => new Promise<string>(r => { resolve = r; }));
  const onSettled = jest.fn();
  const onTimeout = jest.fn();
  startPaymentPolling({ check, onSettled, onTimeout });
  await jest.advanceTimersByTimeAsync(179999);
  expect(check).toHaveBeenCalledTimes(1);
  expect(onTimeout).not.toHaveBeenCalled();
  await jest.advanceTimersByTimeAsync(1);
  expect(onTimeout).toHaveBeenCalledTimes(1);
  resolve('paid');
  await Promise.resolve();
  expect(onSettled).not.toHaveBeenCalled();
});

test('pending status retries then successful payment stops polling', async () => {
  const check = jest.fn().mockResolvedValueOnce('pending').mockResolvedValue('ACTIVE');
  const onSettled = jest.fn();
  const onTimeout = jest.fn();
  startPaymentPolling({ check, onSettled, onTimeout });
  await jest.advanceTimersByTimeAsync(6000);
  expect(onSettled).toHaveBeenCalledWith('paid');
  await jest.advanceTimersByTimeAsync(180000);
  expect(check).toHaveBeenCalledTimes(2);
  expect(onTimeout).not.toHaveBeenCalled();
});

test('cancelled payment settles without waiting for deadline', async () => {
  const check = jest.fn(async () => 'cancelled');
  const onSettled = jest.fn();
  const onTimeout = jest.fn();
  startPaymentPolling({ check, onSettled, onTimeout });
  await jest.advanceTimersByTimeAsync(3000);
  expect(onSettled).toHaveBeenCalledWith('cancelled');
  await jest.advanceTimersByTimeAsync(180000);
  expect(check).toHaveBeenCalledTimes(1);
  expect(onTimeout).not.toHaveBeenCalled();
});

test('cleanup ignores an in-flight reply and clears the deadline', async () => {
  let resolve!: (value: string) => void;
  const check = jest.fn(() => new Promise<string>(r => { resolve = r; }));
  const onSettled = jest.fn();
  const onTimeout = jest.fn();
  const stop = startPaymentPolling({ check, onSettled, onTimeout });
  await jest.advanceTimersByTimeAsync(3000);
  stop();
  resolve('paid');
  await Promise.resolve();
  await jest.advanceTimersByTimeAsync(180000);
  expect(check).toHaveBeenCalledTimes(1);
  expect(onSettled).not.toHaveBeenCalled();
  expect(onTimeout).not.toHaveBeenCalled();
});
