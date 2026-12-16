# Reads the samples of trial.mjs: python tools/summary.py <trial.jsonl> [out.md]
import sys, json, statistics as st
import numpy as np
L = [json.loads(l) for l in open(sys.argv[1]) if l.strip()]; out = []
P = lambda l, p: float(np.percentile(l, p)) if len(l) else float('nan')
def one(r):
    g = np.array(r['gaps']); worst = np.sort(g)[-max(1, len(g) // 100):]
    return dict(fps=1000 / g.mean(), low1=1000 / worst.mean(), p50=P(g, 50), p95=P(g, 95), p99=P(g, 99), worst=g.max(), late=100 * float((g > 33.4).mean()), js50=P(r['js'], 50), js95=P(r['js'], 95), js99=P(r['js'], 99), gpu50=P(r['gpu'], 50), gpu95=P(r['gpu'], 95), draws=r['draws'], tris=r['tris'], heap=r['heap'], tex=r['tex'], buf=r['buf'], start=r['start'] / 1000, files=r['files'], mb=r['mb'], links=r['links'])
NAMES = [('fps', 'average fps', 1, 1), ('low1', '1% low fps', 1, 1), ('p50', 'frame p50 ms', 1, 0), ('p95', 'frame p95 ms', 1, 0), ('p99', 'frame p99 ms', 1, 0), ('worst', 'worst frame ms', 1, 0), ('late', 'frames over 33 ms %', 1, 0), ('js50', 'processor per frame p50 ms', 2, 0), ('js95', 'processor per frame p95 ms', 2, 0), ('js99', 'processor per frame p99 ms', 2, 0), ('gpu50', 'graphics card p50 ms', 2, 0), ('gpu95', 'graphics card p95 ms', 2, 0), ('draws', 'draw calls', 0, 0), ('heap', 'script memory MB', 0, 0), ('tex', 'textures MB', 0, 0), ('buf', 'geometry MB', 1, 0), ('start', 'start to menu s', 1, 0), ('files', 'files before menu', 0, 0), ('mb', 'read before menu MB', 1, 0), ('links', 'shaders made during play', 0, 0)]
for slow in sorted({r['slow'] for r in L}):
    for q in ['low', 'medium', 'high']:
        for place in ['SCHOOL_ENTERED', 'PRESENTATION_COMPLETED']:
            S = {v: [one(r) for r in L if (r['v'], r['q'], r['st'], r['slow']) == (v, q, place, slow)] for v in 'AB'}
            if not S['A'] or not S['B']: continue
            out.append(f"\n### {q.capitalize()}, {'yard, running with the team' if place == 'SCHOOL_ENTERED' else 'classroom, questions'}, {'full speed' if slow == 1 else f'processor slowed {slow}x'} ({len(S['A'])} + {len(S['B'])} samples)\n\n| | original | optimized | change | spread original | spread optimized |\n|---|---|---|---|---|---|")
            for k, n, d, up in NAMES:
                a, b = ([x[k] for x in S[v]] for v in 'AB'); ma, mb = st.median(a), st.median(b); c = '' if not ma else f'{100 * (mb - ma) / ma:+.0f}%'
                out.append(f'| {n} | {ma:.{d}f} | {mb:.{d}f} | {c} | {min(a):.{d}f} to {max(a):.{d}f} | {min(b):.{d}f} to {max(b):.{d}f} |')
out.append(f"\nSamples: {len(L)}, on the charger: {sum(r['battery'] == 2 for r in L)}, fixed work took {min(r['cal'] for r in L if r['slow'] == 1) if any(r['slow'] == 1 for r in L) else 0} to {max(r['cal'] for r in L if r['slow'] == 1) if any(r['slow'] == 1 for r in L) else 0} ms at full speed; problems: {sum(len(r['problems']) for r in L)}")
t = '\n'.join(out); print(t)
if len(sys.argv) > 2: open(sys.argv[2], 'w', encoding='utf8').write(t + '\n')
