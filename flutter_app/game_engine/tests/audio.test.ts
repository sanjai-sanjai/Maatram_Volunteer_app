import { describe, expect, it } from 'vitest';
import { Sound } from '../src/core/audio';

/** A sound card and a game pack that do what the test says. */
function setup() {
  const started: string[] = [], stopped: string[] = [], files = new Map<string, () => void>();
  const node = () => ({ connect: (x: unknown) => x, gain: { setTargetAtTime() {} }, frequency: { value: 0 }, type: '' });
  const ctx = { state: 'running', currentTime: 0, decodeAudioData: async (b: { id: string }) => b, createBiquadFilter: node, createBufferSource: () => { const s = { buffer: null as unknown as { id: string }, playbackRate: { value: 1 }, connect: (x: unknown) => x, onended: null as null | (() => void), start() { started.push(s.buffer.id); live.set(s.buffer.id, s); }, stop() { stopped.push(s.buffer.id); } }; return s; } };
  const live = new Map<string, { onended: null | (() => void) }>(), pack = { has: () => true, json: () => ({}), need: (id: string) => new Promise((ok) => files.set(id, () => ok({ id }))) };
  const s = new Sound(pack as never); Object.assign(s, { ctx, duck: node(), meter: node() });
  const tick = () => new Promise((r) => setTimeout(r, 5));
  return { s, started, stopped, arrive: async (id: string) => { files.get(`voice/${id}.m4a`)!(); await tick(); }, end: async (id: string) => { live.get(`voice/${id}.m4a`)!.onended?.(); await tick(); }, tick };
}
const done = async (p: Promise<boolean>) => Promise.race([p.then((v) => v), new Promise((r) => setTimeout(() => r('waits'), 20))]);

describe('one voice at a time', () => {
  it('plays a line to its end', async () => {
    const t = setup(), a = t.s.say('a'); await t.arrive('a'); expect(await done(a)).toBe('waits'); await t.end('a'); expect(await done(a)).toBe(true);
  });
  it('two lines asked for while their files are still loading: only the newer speaks and both come to an end', async () => {
    const t = setup(), a = t.s.say('a'), b = t.s.say('b'); await t.arrive('a'); await t.arrive('b');
    expect(await done(a)).toBe(true); expect(t.started).toEqual(['voice/b.m4a']); await t.end('b'); expect(await done(b)).toBe(true);
  });
  it('also when the older file arrives last', async () => {
    const t = setup(), a = t.s.say('a'), b = t.s.say('b'); await t.arrive('b'); await t.arrive('a');
    expect(await done(a)).toBe(true); expect(t.started).toEqual(['voice/b.m4a']); await t.end('b'); expect(await done(b)).toBe(true);
  });
  it('a line skipped before its file was there is never heard', async () => {
    const t = setup(), a = t.s.say('a'); t.s.hush(t.s.now); await t.arrive('a'); expect(await done(a)).toBe(true); expect(t.started).toEqual([]);
  });
  it('a line that is over does not stop the next one', async () => {
    const t = setup(), a = t.s.say('a'), first = t.s.now; await t.arrive('a'); const b = t.s.say('b'); await t.arrive('b'); expect(await done(a)).toBe(true);
    t.s.hush(first); expect(t.s.speaking).toBe(true); expect(t.stopped).toEqual(['voice/a.m4a']); t.s.hush(); expect(t.s.speaking).toBe(false); expect(await done(b)).toBe(true);
  });
});
