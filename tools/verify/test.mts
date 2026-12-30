// SPDX-License-Identifier: GPL-2.0-or-later
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { mkdtempSync, rmSync, readFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { createHash } from 'node:crypto'
import { randomStream, compare, roundAway, demoKeys, elapsedClock } from './checks.mts'

test('30,000 unsigned results match the repository C generator', t => {
  const dir = mkdtempSync(join(tmpdir(), 'rng-'))
  t.after(() => rmSync(dir, {recursive: true, force: true}))
  const binary = join(dir, 'reference')
  execFileSync(process.env.CC || 'gcc', ['-std=c11', '-O2', '-Isrc', 'src/mtrand.c',
    'tools/verify/reference.c', '-o', binary])
  const values = execFileSync(binary, {encoding:'utf8'}).trim().split('\n').map(Number)
  assert.equal(values.length, 30000)
  let offset = 0
  for (const seed of [32402394, 0, 0xffffffff]) {
    const rng = randomStream(seed)
    for (let i = 0; i < 10000; i++)
      assert.equal(rng.next(), values[offset++], `seed ${seed}, draw ${i}`)
    assert.equal(rng.calls, 10000)
  }
})

test('big-endian wait, zero run, terminal byte, sliced buffer and invalid lengths', () => {
  const data = new Uint8Array(40)
  data.set([1,0, 7,0,0, 9,0,2, 5], 31)
  assert.deepEqual([...demoKeys(data.subarray(1))], [...Array(256).fill(0),9,9])
  for (const n of [31,34]) assert.throws(() => [...demoKeys(data.slice(0,n))])
})

test('first difference, missing field, skipped tick, truncated and empty traces', () => {
  const a = {tick:0, calls:0, keys:0}
  const b = {tick:1, calls:2, keys:3, x:5}
  assert.equal(compare([a,b],[a,b],2),2)
  assert.throws(() => compare([a,b,b],[a,{...b,x:6},a],3), /tick 1 x: expected 5, got 6/)
  assert.throws(() => compare([a],[{...a,y:0}],1), /tick 0 y/)
  assert.throws(() => compare([b],[b],1), /Expected tick 0/)
  assert.throws(() => compare([a,b],[a],2), /Length mismatch at tick 1/)
  assert.throws(() => compare([],[],1), /Empty/)
})

test('both traces must have the independently expected count', () => {
  const full = [0,1,2,3].map(tick => ({tick, calls:tick, keys:0}))
  const past = {tick:4, calls:4, keys:0}
  assert.equal(compare(full,full,4),4)
  assert.throws(() => compare(full,full,3), /Expected 3 ticks, both traces continue/)
  assert.throws(() => compare(full,full,5), /Expected 5 ticks, both traces stop after 4/)
  const short = full.slice(0,2)
  assert.throws(() => compare(short,short,4), /both traces stop after 2/)
  const long = [...full, past]
  assert.throws(() => compare(long,long,4), /both traces continue/)
  const skipped = [full[0], full[1], full[3], past]
  assert.throws(() => compare(skipped,skipped,4), /Expected tick 2/)
  assert.throws(() => compare(full,skipped,4), /Expected tick 2/)
  const repeated = [full[0], full[1], full[1], full[2]]
  assert.throws(() => compare(repeated,repeated,4), /Expected tick 2/)
  for (const n of [0,-1,1.5,NaN,Infinity,2**53,'4',undefined])
    assert.throws(() => compare(full,full,n as number), /positive safe integer/)
})

test('signed halves and integer storage boundaries', () => {
  assert.deepEqual([-1.5,-0.5,-0.1,0.5,1.5].map(roundAway),[-2,-1,0,1,2])
  assert.deepEqual([...new Uint8Array([256,-1])],[0,255])
  assert.deepEqual([...new Int16Array([32768,-32769])],[-32768,32767])
})

test('cap stalls, drop background time on reset', () => {
  const clock = elapsedClock()
  assert.equal(clock.sample(10),0)
  assert.equal(clock.sample(410),250)
  clock.reset()
  assert.equal(clock.sample(60000),0)
  assert.equal(clock.sample(60016),16)
})

const hashes = [
  '82b997cdf2cdc96d75f117c09df8b4141dadc918b2ba585c27b2c675f52b8f0a',
  '9b68764f0601dec9c020abca82207be20b996d60a6079042757b18a579871569',
  'eb7f320197baf0c5508e683860dd147cd8cb37b28f38e7ed4e0238462e9ec53c',
  '75bc3e3c6e6544e2fbb7a02aa6c52f0e1115e9b1dc6dc481ae11cfad20b4a3f6',
  '87aa3e24f193a61c938ed0acdce9d9f904a93a069967d070add4d626472bc61d'
]
const dir = process.env.DEMO_DIR
if (dir) hashes.forEach((digest, i) => {
  test(`demo.${i+1} input stream`, () => {
    const keys = Uint8Array.from(demoKeys(readFileSync(join(dir, 'demo.' + (i+1)))))
    assert.equal(createHash('sha256').update(keys).digest('hex'),digest)
  })
})
