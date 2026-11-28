// The pure half of lib/poll.ts.

// A fresh array or object is never `===` the last one, so a poll returning the same data would
// re-render everything reading it. Plain data only: a Set or GObject here would compare as `{}`.
const plain = (v: unknown) => Array.isArray(v) || (typeof v === "object" && v !== null && Object.getPrototypeOf(v) === Object.prototype)
const same = <T,>(a: T, b: T) => a === b || (plain(a) && plain(b) && JSON.stringify(a) === JSON.stringify(b))

/** `fn` for a poll: a throw or a rejection is logged and the poll keeps the value it had; a value
 * equal to the last is the last, so readers are not notified of nothing */
export function kept<T>(fn: (prev: T) => T | Promise<T>): (prev: T) => T | Promise<T> {
  return (prev) => {
    const lost = (e: unknown) => { console.error("poll:", e); return prev }
    const dedupe = (v: T) => (same(prev, v) ? prev : v)
    try {
      const v = fn(prev)
      return v instanceof Promise ? v.then(dedupe, lost) : dedupe(v)
    } catch (e) { return lost(e) }
  }
}
