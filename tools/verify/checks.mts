// SPDX-License-Identifier: GPL-2.0-or-later
// Independent MT19937 integer stream for comparison with src/mtrand.c.
export function randomStream(seed: number) {
  const words = new Uint32Array(624)
  words[0] = seed
  for (let i = 1; i < words.length; i++) {
    const prev = words[i - 1]
    words[i] = Math.imul(1812433253, prev ^ (prev >>> 30)) + i
  }
  let calls = 0
  return {
    get calls() { return calls },
    next() {
      const i = calls++ % 624
      const pair = (words[i] & 0x80000000) | (words[(i + 1) % 624] & 0x7fffffff)
      let x = words[(i + 397) % 624] ^ (pair >>> 1) ^ (pair & 1 ? 0x9908b0df : 0)
      words[i] = x
      x ^= x >>> 11
      x ^= (x << 7) & 0x9d2c5680
      x ^= (x << 15) & 0xefc60000
      return (x ^ (x >>> 18)) >>> 0
    }
  }
}

// One value per successful playDemoKeys call, not per display frame.
// The DOS files end with a single unused key byte. Ignore it as demo.c does.
export function* demoKeys(data: Uint8Array) {
  if (data.length < 32 || (data.length - 32) % 3 === 2)
    throw new Error('Incomplete demo header or duration')
  const view = new DataView(data.buffer, data.byteOffset, data.byteLength)
  for (let pos = 30; pos + 1 < data.length; pos += 3) {
    const keys = pos === 30 ? 0 : data[pos - 1]
    const count = view.getUint16(pos, false)
    for (let n = 0; n < count; n++) yield keys
  }
}

// Capture flat integer fields at the same boundary in both implementations.
export type Sample = { tick: number, keys: number, calls: number, [field: string]: number }

// count is the length both traces must have. Take it from a reviewed reference
// run, never from the traces under test: they can stop or overrun together.
export function compare(expected: Iterable<Sample>, actual: Iterable<Sample>, count: number) {
  if (!Number.isSafeInteger(count) || count < 1)
    throw new Error(`Expected count must be a positive safe integer, got ${count}`)
  const a = expected[Symbol.iterator]()
  const b = actual[Symbol.iterator]()
  for (let tick = 0; ; tick++) {
    const left = a.next()
    const right = b.next()
    if (left.done && right.done) {
      if (!tick) throw new Error('Empty traces')
      if (tick !== count) throw new Error(`Expected ${count} ticks, both traces stop after ${tick}`)
      return tick
    }
    if (left.done || right.done) throw new Error(`Length mismatch at tick ${tick}`)
    if (tick === count) throw new Error(`Expected ${count} ticks, both traces continue`)
    const x = left.value
    const y = right.value
    if (x.tick !== tick || y.tick !== tick) throw new Error(`Expected tick ${tick}`)
    const fields = new Set(['keys', 'calls', ...Object.keys(x), ...Object.keys(y)])
    for (const field of fields) {
      if (!Number.isSafeInteger(x[field]) || x[field] !== y[field])
        throw new Error(`tick ${tick} ${field}: expected ${x[field]}, got ${y[field]}`)
    }
  }
}

export function roundAway(x: number) {
  const magnitude = Math.round(Math.abs(x))
  return magnitude === 0 ? 0 : x < 0 ? -magnitude : magnitude
}

// A hidden interval must never be included in the first visible update.
export function elapsedClock() {
  let last: number | undefined
  return {
    reset() { last = undefined },
    sample(now: number) {
      const elapsed = last === undefined ? 0 : Math.max(0, now - last)
      last = now
      return Math.min(250, elapsed)
    }
  }
}
