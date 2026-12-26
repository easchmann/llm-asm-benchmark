import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), d) for d in ("lib", "generate", "check", "time", "analyze")]  # noqa: E401,E702  script folders
import itertools
import speed_common as t
import speed_xform as X
from desc_perf import geomean

data, cells = t.load()
SEL = set(X.ORDER)
kernels = sorted({c["kernel"] for c in cells})
pk = {}
for lab, run, m in t.FIVE:
    cs = t.select(cells, run, m)
    for s in t.SIZES:
        for k, v in t.per_kernel(cs, s).items():
            pk[lab, s, k] = v / t.o3(data, k, s)
def top(score, n=13):
    r = sorted(kernels, key=lambda k: -score(k))
    return r[:n], r[n:n + 3]
out = []
P = out.append
P("| rule | top 13 | in the 13 controls | not in the controls | next 3 |\n|---|---|---|---|---|")
rules = {}
orig = [m[0] for m in t.FIVE[:3]]
new = [m[0] for m in t.FIVE[3:]]
allm = orig + new
def rule(models, sizes, agg):
    def sc(k):
        xs = [pk[m, s, k] for m in models for s in sizes if (m, s, k) in pk]
        return agg(xs)
    return sc
for mname, models in (("Opus 5, Opus 5.5, Kimi-K3", orig), ("MiMo, Kimi-K3.1-Pro", new), ("all five", allm)) + tuple((m, [m]) for m in allm):
    for sname, sizes in (("small", ["small"]), ("large", ["large"]), ("both", t.SIZES)):
        sc = rule(models, sizes, geomean)
        tp, nxt = top(sc)
        rules[mname, sname] = tp
        P(f"| {mname}, {sname}, geomean | {' '.join(tp)} | {len(set(tp) & SEL)} | {' '.join(sorted(set(tp) - SEL))} | {' '.join(nxt)} |")
P("\n(max over models instead of geomean)\n")
P("| rule | top 13 | in the 13 controls | not in the controls |\n|---|---|---|---|")
for mname, models in (("Opus 5, Opus 5.5, Kimi-K3", orig), ("all five", allm)):
    for sname, sizes in (("small", ["small"]), ("large", ["large"]), ("both", t.SIZES)):
        tp, nxt = top(rule(models, sizes, max))
        P(f"| {mname}, {sname}, max | {' '.join(tp)} | {len(set(tp) & SEL)} | {' '.join(sorted(set(tp) - SEL))} |")
P("\n## speed (over gcc -O3, geomean of cells) of the kernels per model, sorted by the mean of all five (small / large)\n")
P("| kernel | in controls | " + " | ".join(allm) + " |\n|---|---|" + "---|" * len(allm))
for k in sorted(kernels, key=lambda k: -geomean(pk[m, s, k] for m in allm for s in t.SIZES)):
    P(f"| {k} | {'yes' if k in SEL else ''} | " + " | ".join(f"{pk[m,'small',k]:.2f} / {pk[m,'large',k]:.2f}" for m in allm) + " |")
print("\n".join(out))
