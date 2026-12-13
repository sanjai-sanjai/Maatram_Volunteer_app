/// Maps web asset URLs used by the React app to bundled Flutter asset keys.
///
/// - `/assets/...`      (React `public/assets`) → `assets/public/...`
/// - `/src/assets/...`  (React `src/assets` imports) → `assets/src/...`
String asset(String webPath) {
  if (webPath.startsWith('assets/')) return webPath;
  if (webPath.startsWith('/src/assets/')) {
    return 'assets/src/${webPath.substring('/src/assets/'.length)}';
  }
  if (webPath.startsWith('/assets/')) {
    return 'assets/public/${webPath.substring('/assets/'.length)}';
  }
  return 'assets/public/$webPath';
}

/// `A` constant in mq.tsx (`/assets`).
String a(String rel) => 'assets/public/$rel';
