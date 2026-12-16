import { Engine, Mesh, Texture, type AssetContainer } from './babylon';

/** A short fingerprint of a file's bytes. */
function mark(b: Uint8Array) {
  const w = new Uint32Array(b.slice(0, b.length & ~3).buffer); let x = 0x811c9dc5, y = 0x1234567;
  for (let i = 0; i < w.length; i++) { x = Math.imul(x ^ w[i], 0x01000193); y = Math.imul(y ^ (w[i] >>> 7 | w[i] << 25), 0x5bd1e995); }
  return `${b.length}.${(x >>> 0).toString(36)}.${(y >>> 0).toString(36)}`;
}

type Own = { updateURL(url: string, buffer?: unknown, ...more: unknown[]): void };
let taught = false;
/**
 * Two savings while model files are read:
 * the same picture in several files (logos, skin reliefs) is sent to the graphics card once, and pictures are unpacked beside the game instead of in it.
 */
export function teachPictures(engine: Engine) {
  const f = (engine as unknown as { _features: Record<string, boolean> })._features;
  if (typeof createImageBitmap === 'function') {
    f.forceBitmapOverHTMLImageElement = true;
    engine.createImageBitmap = async (image, options) => { const b = await createImageBitmap(image, options); setTimeout(() => b.close(), 3000); return b; }; // it is on the graphics card by then
  }
  if (taught) return; taught = true;
  const p = Texture.prototype as unknown as Own, first = p.updateURL;
  p.updateURL = function (this: Own, url, buffer, ...more) { first.call(this, buffer instanceof Uint8Array ? 'data:picture/' + mark(buffer) : url, buffer, ...more); };
  // The outline box of a posed body is worked out from all its corners. The engine would keep those corners as single points for mouse picking, which the game never does.
  const m = Mesh.prototype, box = m.refreshBoundingInfo;
  m.refreshBoundingInfo = function (this: Mesh, a = false, b = false) { return box.call(this, typeof a === 'object' ? a : { applySkeleton: a, applyMorph: b, updatePositionsArray: false }); };
}

/** The pictures of this model are on the graphics card: lets go of their files. (If the card ever loses them, the page starts again, see game.ts.) */
export function letGo(c: AssetContainer) {
  for (const t of c.textures as unknown as { isReady(): boolean; _buffer?: unknown; _texture?: { _buffer?: unknown } | null }[]) if (t.isReady()) { t._buffer = null; if (t._texture) t._texture._buffer = null; }
}
