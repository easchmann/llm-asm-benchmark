#!/usr/bin/env python3
# hand labels for validating the classifier (rules + judge), blind to model, run and final label
# usage: python3 scripts/analyze/ea_label.py sample [--n 100]   same number per final main category, at most one attempt per cell
#        python3 scripts/analyze/ea_label.py label [--dry-run]   label one attempt at a time (resumable, appends to labels.csv)
#        python3 scripts/analyze/ea_label.py agree               write agreement.md
# validation_sample.csv holds the hidden fields; label reads only validation_ids.txt and the task inputs

import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), d) for d in ("lib", "generate", "check", "time", "analyze")]  # noqa: E401,E702  script folders
import argparse
import collections
import csv
import json
import os
import random
import re
import subprocess
import tempfile
import time

from ea_common import CATEGORIES, LAB, OUT, RUNS, asm_file, kernel_dir
from ea_judge import CATS, MODEL_RE, blind_id, evidence, read
from ea_tables import kappa
from md import heading, table

SAMPLE = os.path.join(LAB, "validation_sample.csv")
IDS = os.path.join(LAB, "validation_ids.txt")
LABELS = os.path.join(LAB, "labels.csv")
HIDDEN = ["id", "run", "tag", "model", "kernel", "level", "stage", "category", "subtype", "secondary", "source",
          "judge_model", "blind", "evidence"]
SUBS = {c: sorted(s) for c, s in CATS.items()}
SUBS["X"] = ["no_code", "incomplete"]
RUBRIC = """A asm/syntax (did not assemble) | B link/symbol | G crash/timeout cause unknown
X no usable code: no_code, incomplete (cut off, no ret, or a visibly unfinished draft: core computation missing)
C ABI: callee_saved stack_pointer stack_alignment arg_registers stack_args return_register vzeroupper
D instr: shuffle_permute_blend lane_order packed_scalar horizontal_reduction aligned_access element_size
         vector_width addressing reg_conflict flags_condition isa operand_order other_semantics
E tails: tail small_n (only if the multiple-of-width sizes pass, or exactly those fail because the remainder
         code runs for a remainder of 0)
F algorithm: loop_bounds indexing stride math update_order initialization other_algorithm
main = the error that alone explains the failure (esp. the multiple-of-8 sizes); D if the intended algorithm is right
same failing sizes: the error behind the observed failure (crash site, first wrong value) is main
timeout: D reg_conflict if a correctly written loop counter or bound is overwritten, F if it is written wrong
own stack slots (spills, pushed copies) at a wrong offset: D addressing; C stack_args only for the caller's stack args
off-by-one loop test: wrong bound value F loop_bounds, right bound but wrong condition code D flags_condition
swapped vpshufb table/control or wrong FMA form (132/213/231): D operand_order; psrldq for pslldq: D shuffle_permute_blend
three-register imul that assembles as APX and raises SIGILL: D isa; pointer advanced twice per row: F indexing
reloaded from a push slot that never held the value: D reg_conflict (stored at another offset: D addressing)"""


def final_rows():
    rows = list(csv.DictReader(open(os.path.join(OUT, "failures.csv"))))
    if any(float(r["weight"]) != 1.0 for r in rows):
        raise SystemExit("failures.csv still has weighted (sampled) rows: judge every pending attempt and run ea_tables.py")
    return rows


def sample(n, seed=1):
    if os.path.exists(LABELS):
        raise SystemExit(f"{LABELS} exists: not redrawing the sample")
    rows = final_rows()
    judged = {(j["run"], j["tag"]): j for j in map(json.loads, open(os.path.join(LAB, "judge.jsonl")))}
    by_cat = collections.defaultdict(list)
    for r in rows:
        by_cat[r["category"]].append(r)
    cats = sorted(by_cat, key=lambda c: len(by_cat[c]))
    share, left = {}, n // len(cats) * len(cats)
    for i, c in enumerate(cats):
        share[c] = min(len(by_cat[c]), left // (len(cats) - i))
        left -= share[c]
    rng = random.Random(seed)
    picked = []
    for c in sorted(by_cat):
        strata = collections.defaultdict(list)
        for r in by_cat[c]:
            strata[r["run"], r["model"]].append(r)
        pools = [rng.sample(v, len(v)) for _, v in sorted(strata.items())]
        rng.shuffle(pools)
        cells, got = set(), []
        while len(got) < share[c] and any(pools):
            for pool in pools:
                while pool and (pool[-1]["run"], pool[-1]["tag"].rsplit(".r", 1)[0]) in cells:
                    pool.pop()
                if pool and len(got) < share[c]:
                    r = pool.pop()
                    cells.add((r["run"], r["tag"].rsplit(".r", 1)[0]))
                    got.append(r)
        picked += got
    rng.shuffle(picked)
    with open(SAMPLE, "w", newline="") as f:
        w = csv.DictWriter(f, HIDDEN)
        w.writeheader()
        for r in picked:
            j = judged.get((r["run"], r["tag"]), {}) if r["source"] == "judge" else {}
            w.writerow({**{k: r[k] for k in HIDDEN if k in r}, "id": blind_id(r["run"], r["tag"]),
                        "judge_model": j.get("judge_model", ""), "blind": j.get("blind", False)})
    with open(IDS, "w") as f:
        f.writelines(blind_id(r["run"], r["tag"]) + "\n" for r in picked)
    print(f"{len(picked)} attempts -> {SAMPLE}", dict(sorted(collections.Counter(r["category"] for r in picked).items())),
          dict(collections.Counter(r["run"] for r in picked)), dict(collections.Counter(r["model"] for r in picked)))


def redact(text, row):
    text = text.replace(row["tag"], "attempt").replace(row["tag"].rsplit(".r", 1)[0], "attempt")
    return MODEL_RE.sub("[model]", re.sub(r"(?:/[^\s/:]+)+/", "", text))


def show_text(row):
    if row["stage"] in ("wrong", "crash", "timeout"):
        return evidence(row, blind=True)
    kdir = kernel_dir(row["kernel"])
    spec = json.load(open(os.path.join(kdir, "spec.json")))
    rt = os.path.join(LAB, "retest", row["run"], row["tag"] + ".json")
    build = json.load(open(rt)).get("build", "") if os.path.exists(rt) else ""
    asm = read(asm_file(row["run"], row["tag"])).splitlines()[:500]
    return redact("\n\n".join([f"Function: {spec['signature']}",
                               "Task description given to the model:\n" + read(os.path.join(kdir, row["level"] + ".txt")).strip(),
                               f"Build stage: {row['stage']}\n" + (build.strip() or "(no build output)"),
                               "Assembly (line numbers added):\n" + "\n".join(f"{i:4d} | {l}" for i, l in enumerate(asm, 1))]), row)


def page(text):
    with tempfile.NamedTemporaryFile("w", suffix=".txt", delete=False) as f:
        f.write(text)
    subprocess.run(["less", "-R", "--mouse", "-Psspace b arrows or mouse wheel scroll  g top  G end  q back to labelling  (line %lb of %L)", f.name])
    os.remove(f.name)


def prompt_line(subs=None):
    if subs:
        return "  ".join(f"{j}:{s}" for j, s in enumerate(subs)) + "\nsubtype number or name (enter = none): "
    return "category A-G/X (append ? if unsure, ? alone = no idea), s = skip, v = view again, q = save and quit: "


def label(dry_run=False):
    inputs = {blind_id(r["run"], r["tag"]): r for r in csv.DictReader(open(os.path.join(LAB, "rules.csv")))}
    ids = open(IDS).read().split()
    done = {r["id"] for r in csv.DictReader(open(LABELS))} if os.path.exists(LABELS) else set()
    todo = collections.deque(i for i in ids if i not in done)
    if dry_run:
        i = todo[0]
        print(f"[{len(done) + 1}/{len(ids)}] {i}  (stage {inputs[i]['stage']})\n\n{RUBRIC}\n\n{show_text(inputs[i])}\n")
        print(RUBRIC + "\n" + prompt_line())
        return
    new = not os.path.exists(LABELS)
    with open(LABELS, "a", newline="") as f:
        w = csv.writer(f)
        if new:
            w.writerow(["id", "category", "subtype", "unsure", "note", "time"])
        while todo:
            i = todo.popleft()
            row = inputs[i]
            text = f"[{len(ids) - len(todo)}/{len(ids)}] {i}  (stage {row['stage']})\n\n{RUBRIC}\n\n{show_text(row)}\n"
            page(text)
            while True:
                print(f"\n[{len(ids) - len(todo)}/{len(ids)}] {i}\n{RUBRIC}")
                v = input(prompt_line()).strip().upper()
                if v == "V":
                    page(text)
                elif v in ("Q", "S", "?") or v.rstrip("?") in CATEGORIES:
                    break
            if v == "Q":
                return
            if v == "S":
                todo.append(i)
                continue
            cat, unsure, sub = v.rstrip("?"), v.endswith("?"), ""
            if cat:
                subs = SUBS[cat]
                while True:
                    s = input(prompt_line(subs)).strip()
                    if not s or s in subs or (s.isdigit() and int(s) < len(subs)):
                        sub = subs[int(s)] if s.isdigit() else s
                        break
            note = input("note (enter = none): ").strip()
            w.writerow([i, cat, sub, int(unsure), note, time.strftime("%Y-%m-%d %H:%M")])
            f.flush()


def boot(pairs, stat, reps=2000, seed=1):
    strata = collections.defaultdict(list)
    for p in pairs:
        strata[p[1]].append(p)
    rng, vals = random.Random(seed), []
    for _ in range(reps):
        s = [p for v in strata.values() for p in rng.choices(v, k=len(v))]
        vals.append(stat(s))
    vals.sort()
    return vals[int(0.025 * reps)], vals[int(0.975 * reps) - 1]


def weighted_kappa(pairs, prev):
    n_c = collections.Counter(b for _, b, *_ in pairs)
    w = [prev.get(b, 0) / n_c[b] for _, b, *_ in pairs]
    tot = sum(w)
    po = sum(wi for wi, (a, b, *_) in zip(w, pairs) if a == b) / tot
    ca, cb = collections.Counter(), collections.Counter()
    for wi, (a, b, *_) in zip(w, pairs):
        ca[a] += wi / tot
        cb[b] += wi / tot
    pe = sum(ca[k] * cb[k] for k in ca)
    return po, (po - pe) / (1 - pe) if pe < 1 else 1.0


def agree():
    hidden = {r["id"]: r for r in csv.DictReader(open(SAMPLE))}
    labels = {r["id"]: r for r in csv.DictReader(open(LABELS))}
    rows = [r for r in final_rows() if r["source"] == "judge"]
    prev = {c: v / len(rows) for c, v in collections.Counter(r["category"] for r in rows).items()}
    rule = {i: l for i, l in labels.items() if hidden[i]["source"] == "rule"}
    labels = {i: l for i, l in labels.items() if i not in rule}
    pairs = [(l["category"], hidden[i]["category"], hidden[i]["source"], i) for i, l in labels.items() if l["category"]]
    sure = [p for p in pairs if labels[p[3]]["unsure"] != "1"]
    k = lambda ps: kappa([(a, b) for a, b, *_ in ps])
    acc = lambda ps: sum(a == b for a, b, *_ in ps) / len(ps) if ps else float("nan")
    fmt = lambda ps: (f"n={len(ps)}, raw agreement {acc(ps):.0%}, kappa {k(ps):.2f} "
                      f"(95% CI {boot(ps, k)[0]:.2f}-{boot(ps, k)[1]:.2f})") if ps else "n=0"
    with open(os.path.join(LAB, "agreement.md"), "w") as f, contextlib_stdout(f):
        heading(f"Agreement of hand labels with the judge ({len(labels)} labelled, "
                f"{sum(r['source'] == 'judge' for r in hidden.values())} judge verdicts in the sample)")
        print("Only judge verdicts are validated; rule labels are deterministic checks (build stage, ABI checks, "
              "size sweep) and the hand labels of rule-assigned attempts are listed at the end. "
              "CIs: stratified bootstrap over the sample (2000 resamples, strata = final category). "
              f"{len(labels) - len(pairs)} attempts marked '?' without a category are left out; "
              f"{len(pairs) - len(sure)} more are marked unsure.\n")
        print(f"- all: {fmt(pairs)}")
        print(f"- without unsure: {fmt(sure)}")
        po, wk = weighted_kappa(pairs, prev)
        lo, hi = boot(pairs, lambda ps: weighted_kappa(ps, prev)[1])
        print(f"\nPrevalence-weighted (each category weighted by its share among all {len(rows)} judge verdicts "
              f"of the three runs instead of its share in the stratified sample): agreement {po:.0%}, "
              f"kappa {wk:.2f} (95% CI {lo:.2f}-{hi:.2f}).\n")
        cats = [c for c in CATEGORIES if any(c in (a, b) for a, b, *_ in pairs)]
        heading("Per final category")
        table(["category", "share of judge verdicts", "in sample", "my labels", "agreement within stratum", "kappa (one vs rest)"],
              [[c, f"{100 * prev.get(c, 0):.1f}%", sum(b == c for _, b, *_ in pairs), sum(a == c for a, *_ in pairs),
                f"{acc([p for p in pairs if p[1] == c]):.0%}" if any(p[1] == c for p in pairs) else "-",
                f"{kappa([(a == c, b == c) for a, b, *_ in pairs]):.2f}"] for c in cats])
        heading("Confusion (rows: my label, columns: final label)")
        table(["mine \\ final"] + cats, [[a] + [sum(x == a and y == b for x, y, *_ in pairs) for b in cats] for a in cats])
        both = [(labels[p[3]]["subtype"], hidden[p[3]]["subtype"]) for p in pairs if p[0] == p[1] and labels[p[3]]["subtype"]]
        heading("Subtype agreement (same main category, both gave a subtype)")
        print(f"{sum(a == b for a, b in both)} of {len(both)} agree" + (f" ({sum(a == b for a, b in both) / len(both):.0%})." if both else ".") + "\n")
        heading("Disagreements")
        table(["id", "mine", "final", "source", "unsure", "my note", "final evidence"],
              [[i, f"{l['category'] or '?'} {l['subtype']}", f"{hidden[i]['category']} {hidden[i]['subtype']}",
                hidden[i]["source"], "yes" if l["unsure"] == "1" else "", l["note"].replace("|", "/"),
                hidden[i]["evidence"].replace("|", "/").replace("\n", " ")[:300]]
               for i, l in labels.items() if l["category"] != hidden[i]["category"] or
               (l["subtype"] and l["subtype"] != hidden[i]["subtype"])])
        heading(f"Hand labels of rule-assigned attempts (not part of the validation; {len(rule)} labelled, "
                f"{sum(l['category'] == hidden[i]['category'] for i, l in rule.items())} with the rule's category)")
        table(["id", "mine", "rule", "my note", "rule evidence"],
              [[i, f"{l['category'] or '?'} {l['subtype']}", f"{hidden[i]['category']} {hidden[i]['subtype']}",
                l["note"].replace("|", "/"), hidden[i]["evidence"].replace("|", "/").replace("\n", " ")[:300]]
               for i, l in rule.items() if l["category"] != hidden[i]["category"] or
               (l["subtype"] and l["subtype"] != hidden[i]["subtype"])])
    print(open(os.path.join(LAB, "agreement.md")).read()[:3000])


def contextlib_stdout(f):
    import contextlib
    return contextlib.redirect_stdout(f)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("cmd", choices=["sample", "label", "agree"])
    p.add_argument("--n", type=int, default=100)
    p.add_argument("--dry-run", action="store_true", help="label: show the first unlabelled attempt, write nothing")
    args = p.parse_args()
    if args.cmd == "sample":
        sample(args.n)
    elif args.cmd == "label":
        label(args.dry_run)
    else:
        agree()


if __name__ == "__main__":
    main()
