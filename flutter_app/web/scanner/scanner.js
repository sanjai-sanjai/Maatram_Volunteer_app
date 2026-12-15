// The page's side of the QR reader (see worker.js). The mobile_scanner plugin
// looks for `ZXingWASM` and hands it every camera picture; it skips its own
// download because the script tag in index.html carries the id it looks for.
// `maatramQr` is for the app itself (lib/core/platform/qr_reader_web.dart).
(() => {
  const folder = new URL('.', document.currentScript.src);
  const waiting = new Map();
  let worker = null;
  let count = 0;
  let retryAt = 0;
  let failed = false;
  let blurry = 0; // rises with pictures that show a code that can't be read

  function start() {
    worker = new Worker(new URL('worker.js', folder));
    worker.onmessage = ({ data }) => {
      if (data.error) return stop(data.error);
      const job = waiting.get(data.id);
      waiting.delete(data.id);
      clearTimeout(job.timer);
      failed = false;
      blurry = data.found.length ? 0 : data.seen ? Math.min(6, blurry + 1) : Math.max(0, blurry - 1);
      job.resolve(data.found);
    };
    worker.onerror = (e) => stop(e.message || 'The QR reader could not be loaded.');
  }

  // Not loaded, crashed or stuck: start afresh with a later picture.
  function stop(reason) {
    worker?.terminate();
    worker = null;
    retryAt = Date.now() + 1000;
    failed = true;
    console.warn('QR reader:', reason);
    for (const job of waiting.values()) {
      clearTimeout(job.timer);
      job.reject(new Error(reason));
    }
    waiting.clear();
  }

  function ask(image, photo) {
    if (!worker) {
      if (Date.now() < retryAt) return Promise.reject(new Error('The QR reader is restarting.'));
      start();
    }
    const id = ++count;
    return new Promise((resolve, reject) => {
      waiting.set(id, { resolve, reject, timer: setTimeout(() => stop('No answer for a minute.'), 60000) });
      const rgba = image.data.buffer;
      worker.postMessage({ id, rgba, width: image.width, height: image.height, turn: id, photo }, [rgba]);
    });
  }

  window.ZXingWASM = { readBarcodes: (image) => ask(image, false) };

  window.maatramQr = {
    /** True while the reader can't be loaded. */
    get failed() {
      return failed;
    },
    /** True while a code is in view but too blurred, small or far away to read. */
    get blurry() {
      return blurry >= 4;
    },
    /** Loads the reader ahead of time. */
    prepare() {
      if (!worker) start();
    },
    /** The text of the QR code in a photo file, or null. */
    async readPhoto(bytes) {
      const photo = await createImageBitmap(new Blob([bytes]));
      const k = Math.min(1, 2400 / Math.max(photo.width, photo.height));
      const canvas = document.createElement('canvas');
      canvas.width = Math.round(photo.width * k);
      canvas.height = Math.round(photo.height * k);
      const ctx = canvas.getContext('2d', { willReadFrequently: true });
      ctx.drawImage(photo, 0, 0, canvas.width, canvas.height);
      photo.close();
      retryAt = 0;
      const found = await ask(ctx.getImageData(0, 0, canvas.width, canvas.height), true);
      return found.length ? found[0].text : null;
    },
  };
})();
