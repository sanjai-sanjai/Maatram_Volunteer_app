import { describe, expect, it } from 'vitest';
import { mouthAt, parse, VIS } from '../src/core/lips';
import { Sound } from '../src/core/audio';

const at = (code: string, sec: number) => { const o = new Float32Array(VIS.length), open = mouthAt(parse(code), sec, o); return { open, ...Object.fromEntries(VIS.map((v, i) => [v, +o[i].toFixed(3)])) } as Record<string, number>; };

describe('mouth shapes from the recording', () => {
  it('reads shapes and their start times', () => {
    const l = parse('X0A12D25X300');
    expect([...l.t].map((t) => +t.toFixed(2))).toEqual([0, .12, .25, 3]);
    expect(l.s.length).toBe(4);
  });
  it('holds each shape until the next one comes near', () => {
    expect(at('X0A12D25X300', .05)).toMatchObject({ open: 0, PP: 0, aa: 0 });
    expect(at('X0A12D25X300', .14)).toMatchObject({ PP: 1, aa: 0 });
    expect(at('X0A12D25X300', 1)).toMatchObject({ PP: 0, aa: 1 });
    expect(at('X0A12D25X300', 1).open).toBeCloseTo(1, 1);
  });
  it('moves into the next shape just before it is heard, and is fully there when it is', () => {
    const half = at('X0D10F100', .965), there = at('X0D10F100', 1);
    expect(half.aa).toBeGreaterThan(.2); expect(half.aa).toBeLessThan(.8); expect(half.U).toBeGreaterThan(.1);
    expect(there).toMatchObject({ aa: 0, U: .9 });
  });
  it('rests before the first shape and after the last', () => {
    expect(at('A50X90', .2).open).toBe(0);
    expect(at('A50D60X90', 5)).toMatchObject({ open: 0, aa: 0, PP: 0 });
  });
  it('has the lips together for m, b, p and the teeth on the lip for f, v', () => {
    expect(at('A0X50', .1)).toMatchObject({ PP: 1, FF: 0 });
    expect(at('G0X50', .1)).toMatchObject({ PP: 0, FF: 1 });
  });
});

describe('the speaking face follows the sound card clock', () => {
  function setup(lips: Record<string, { c: string }> | null) {
    const node = () => ({ connect: (x: unknown) => x, gain: { setTargetAtTime() {} }, frequency: { value: 0 }, type: '' });
    const ctx = { state: 'running', currentTime: 10, outputLatency: 0, baseLatency: 0, decodeAudioData: async (b: unknown) => b, createBiquadFilter: node, createBufferSource: () => ({ buffer: null, playbackRate: { value: 1 }, connect: (x: unknown) => x, onended: null, start() {}, stop() {} }) };
    const pack = { has: (p: string) => p !== 'lips.json' || !!lips, need: async (p: string) => ({ p }), json: () => lips };
    const s = new Sound(pack as never); Object.assign(s, { ctx, duck: node(), meter: node() });
    return { s, ctx };
  }
  it('shows the shape of the moment being heard', async () => {
    const { s, ctx } = setup({ a: { c: 'X0D50A100X150' } }), out = new Float32Array(7);
    void s.say('a'); await new Promise((r) => setTimeout(r, 5));
    ctx.currentTime = 10.7; expect(s.lips(out)).toBeGreaterThan(.9); expect(out[2]).toBe(1); // 0.7 s in: wide open
    ctx.currentTime = 11.2; s.lips(out); expect(out[0]).toBe(1); // 1.2 s in: lips together
  });
  it('lines without lip sync say so, and the voice still plays', async () => {
    const { s } = setup(null), out = new Float32Array(7);
    void s.say('a'); await new Promise((r) => setTimeout(r, 5));
    expect(s.speaking).toBe(true); expect(s.lips(out)).toBe(-1);
  });
});
