import { Effect, type Camera, type DefaultRenderingPipeline, type ImageProcessingConfiguration } from './babylon';
import { imageProcessingPixelShader } from '@babylonjs/core/Shaders/imageProcessing.fragment';

// On High the glow is added to the picture and then the colours are treated. The engine does that in two passes over the whole picture; here it is one, with the same arithmetic.
// (Reading neighbouring points directly in the sharpening and edge smoothing was tried as well and was slower.)

/** Every replacement must hit: a new engine version with another shader text is noticed at once, not by a wrong picture. */
const swap = (text: string, list: [string, string][]) => list.reduce((t, [a, b]) => { if (!t.includes(a)) throw new Error('finishing pass: "' + a + '" not found'); return t.replace(a, b); }, text);
export const FINISH = swap(imageProcessingPixelShader.shader, [['uniform sampler2D textureSampler;', 'uniform sampler2D textureSampler;uniform sampler2D bloomBlur;uniform float bloomWeight;'], ['vec4 result=texture2D(textureSampler,vUV);', 'vec4 result=texture2D(textureSampler,vUV);result.rgb+=texture2D(bloomBlur,vUV).rgb*bloomWeight;']]);
export function teachFinish() { Effect.ShadersStore.bloomMergePixelShader = FINISH; }

type Pass = { aspectRatio: number; updateEffect(defines: string, uniforms: string[], samplers: string[]): void; onApplyObservable: { add(f: (e: Effect) => void): void } };
/** Whenever the glow is on, the pass that adds it treats the colours as well and the separate colour pass leaves the chain. The engine builds its chain anew now and then, so this is repeated each time. */
export function finishWithGlow(p: DefaultRenderingPipeline, cam: Camera, look: ImageProcessingConfiguration) {
  const taught = new WeakSet<object>(), C = look.constructor as typeof ImageProcessingConfiguration;
  const set = () => {
    if (!p.bloomEnabled || !p.imageProcessing) return;
    const b = (p as unknown as { bloom: { _effects: Pass[] } }).bloom, first = b._effects[0], merge = b._effects[b._effects.length - 1];
    const d: Record<string, unknown> = { FROMLINEARSPACE: true }, uniforms = ['scale', 'bloomWeight'], samplers = ['textureSampler', 'bloomBlur']; look.prepareDefines(d as never, true);
    C.PrepareUniforms(uniforms, d as never); C.PrepareSamplers(samplers, d as never);
    merge.updateEffect(Object.entries(d).map(([k, v]) => (typeof v === 'number' || typeof v === 'string' ? `#define ${k} ${v}\n` : v ? `#define ${k}\n` : '')).join(''), uniforms, samplers);
    if (!taught.has(merge)) { taught.add(merge); merge.onApplyObservable.add((e) => look.bind(e, first.aspectRatio)); }
    cam.detachPostProcess(p.imageProcessing);
  };
  p.onBuildObservable.add(set); set();
}
