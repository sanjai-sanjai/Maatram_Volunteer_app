import type { Engine } from './babylon';

/**
 * Measuring on a real phone, for development only. It is loaded when the address has ?perf=1, which the app adds only in debug and
 * profile builds started with --dart-define=GAME_PERF=true. Every ten seconds one line "MQPERF {…}" goes to the device log.
 */
export async function watch(game: unknown) {
  const g = game as { tick(dt: number): void; paused: boolean; quest?: { state: string }; settings: { quality: string }; stage: { engine: Engine } };
  const e = g.stage.engine as unknown as { _gl: WebGL2RenderingContext; _drawCalls?: { current: number }; getRenderWidth(): number; getRenderHeight(): number; getGlInfo(): { renderer: string } }, gl = e._gl;
  const ext = gl.getExtension('EXT_disjoint_timer_query_webgl2') as { TIME_ELAPSED_EXT: number; GPU_DISJOINT_EXT: number } | null;
  const adapter = await (navigator as unknown as { gpu?: { requestAdapter(): Promise<unknown> } }).gpu?.requestAdapter().catch(() => null);
  const gaps: number[] = [], work: number[] = [], card: number[] = [], open: WebGLQuery[] = []; let last = 0, since = performance.now(), n = 0;
  const box = document.createElement('pre'); box.style.cssText = 'position:fixed;left:8px;bottom:8px;z-index:99;margin:0;padding:6px 8px;background:#000a;color:#9f9;font:11px/1.35 monospace;pointer-events:none;white-space:pre'; document.body.append(box);
  const first = g.tick;
  g.tick = function (dt: number) {
    const t = performance.now(), q = ext && open.length < 6 && n++ % 4 === 0 ? gl.createQuery() : null; if (last) gaps.push(t - last); last = t;
    if (q) gl.beginQuery(ext!.TIME_ELAPSED_EXT, q);
    first.call(g, dt);
    if (q) { gl.endQuery(ext!.TIME_ELAPSED_EXT); open.push(q); }
    work.push(performance.now() - t);
    while (open.length && gl.getQueryParameter(open[0], gl.QUERY_RESULT_AVAILABLE)) { const o = open.shift()!; if (!gl.getParameter(ext!.GPU_DISJOINT_EXT)) card.push(gl.getQueryParameter(o, gl.QUERY_RESULT) / 1e6); gl.deleteQuery(o); }
    if (t - since > 10000) { report(t - since); since = t; }
  };
  const at = (l: number[], p: number) => (l.length ? +[...l].sort((a, b) => a - b)[Math.min(l.length - 1, Math.floor(l.length * p))].toFixed(1) : null);
  function report(ms: number) {
    const heap = (performance as unknown as { memory?: { usedJSHeapSize: number } }).memory?.usedJSHeapSize;
    const r = { state: g.quest?.state ?? 'menu', paused: g.paused, quality: g.settings.quality, fps: +((gaps.length * 1000) / ms).toFixed(1), frame: [at(gaps, .5), at(gaps, .95), at(gaps, .99)], late: gaps.filter((x) => x > 33.4).length, script: [at(work, .5), at(work, .95)], gpu: ext ? [at(card, .5), at(card, .95)] : 'not offered', draws: e._drawCalls?.current ?? null, heapMB: heap ? Math.round(heap / 1048576) : null, size: `${e.getRenderWidth()}x${e.getRenderHeight()}`, card: e.getGlInfo().renderer, webgpu: !!adapter, up: Math.round(performance.now() / 1000) };
    console.info('MQPERF ' + JSON.stringify(r)); gaps.length = work.length = card.length = 0;
    box.textContent = `${r.fps} fps  ${r.frame.join(' / ')} ms\nscript ${r.script.join(' / ')} ms  gpu ${Array.isArray(r.gpu) ? r.gpu.join(' / ') : r.gpu}\n${r.draws} draws  ${r.heapMB ?? '?'} MB  ${r.quality} ${r.size}`;
  }
}
