type TerminalStatus = 'paid' | 'cancelled' | 'failed' | 'refunded';

const PAID = ['paid', 'active', 'succeeded', 'provisioned'];

type Options = {
  check: () => Promise<string>;
  onSettled: (status: TerminalStatus) => void;
  onTimeout: () => void;
  intervalMs?: number;
  timeoutMs?: number;
};

/** One check at a time, with an independent deadline even if the network hangs. */
export function startPaymentPolling({
  check,
  onSettled,
  onTimeout,
  intervalMs = 3000,
  timeoutMs = 180000,
}: Options): () => void {
  let stopped = false;
  let next: ReturnType<typeof setTimeout> | null = null;
  const deadlineAt = Date.now() + timeoutMs;
  const deadline = setTimeout(expire, timeoutMs);

  function stop() {
    stopped = true;
    clearTimeout(deadline);
    if (next !== null) {
      clearTimeout(next);
      next = null;
    }
  }

  function expire() {
    if (stopped) return;
    stop();
    onTimeout();
  }

  async function poll() {
    next = null;
    if (stopped) return;
    if (Date.now() >= deadlineAt) {
      expire();
      return;
    }
    let status = '';
    try {
      status = (await check()).toLowerCase();
    } catch {
      // A transient network failure should not stop retries or extend the deadline.
    }
    if (stopped) return;
    if (Date.now() >= deadlineAt) {
      expire();
      return;
    }

    const terminal: TerminalStatus | null = PAID.includes(status)
      ? 'paid'
      : status === 'cancelled' || status === 'failed' || status === 'refunded'
      ? status
      : null;
    if (terminal !== null) {
      stop();
      onSettled(terminal);
      return;
    }
    next = setTimeout(poll, intervalMs);
  }

  next = setTimeout(poll, intervalMs);
  return stop;
}
