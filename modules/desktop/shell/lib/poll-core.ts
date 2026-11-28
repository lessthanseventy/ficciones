// The pure half of lib/poll.ts.

/** `fn` for a poll: a throw or a rejection is logged and the poll keeps the value it had */
export function kept<T>(fn: (prev: T) => T | Promise<T>): (prev: T) => T | Promise<T> {
  return (prev) => {
    const lost = (e: unknown) => { console.error("poll:", e); return prev }
    try {
      const v = fn(prev)
      return v instanceof Promise ? v.catch(lost) : v
    } catch (e) { return lost(e) }
  }
}

/** For a poll that builds fresh plain data each tick: a value JSON-equal to the last is the last,
 * so readers are not notified of nothing. Not for a poll that changes its previous value in
 * place (a history array): prev would equal its own copy for ever. */
export function distinct<T>(fn: (prev: T) => T | Promise<T>): (prev: T) => T | Promise<T> {
  return (prev) => {
    const pick = (v: T) => (JSON.stringify(v) === JSON.stringify(prev) ? prev : v)
    const v = fn(prev)
    return v instanceof Promise ? v.then(pick) : pick(v)
  }
}
