#!/usr/bin/env python3
"""Compare the rebuilt results with the numbers stated in the paper text (a fixed list, see CHECKS below).

Every row: statement, paper value, rebuilt value, difference. Counts are over cells (answers), as in the paper's
sentences: "textbook" = the 21 variants of the pass table (cohort textbook-21, 8,205 final passing cells in the paper),
"main runs" = desc_claude + desc_full (16 variants), "application" = desc_spark, "library" = desc_lib.
A cell is "timed" if the status at both benchmark sizes comes from the timing data on main (source timing), "checked"
if it was run in check mode here instead.

usage: python3 scripts/paper_checks.py --endpoint strict_endpoint.jsonl --sizes sizes.jsonl --heldout heldout.csv
          --poison recheck.jsonl --mutants mutant_detection.csv --out FILE"""
import argparse, collections, csv, json

BLAS1 = {"axpy", "dot", "nrm2", "scal"}


def main():
    ap = argparse.ArgumentParser()
    for a in ("--endpoint", "--sizes", "--heldout", "--poison", "--mutants", "--out"):
        ap.add_argument(a, required=True)
    args = ap.parse_args()
    cells = [json.loads(l) for l in open(args.endpoint)]
    sizes = {(r["run"], r["cell"]): r for r in map(json.loads, open(args.sizes))}
    ho = {(r["run"], r["cell"]): r for r in csv.DictReader(open(args.heldout))}
    po = {}
    for l in open(args.poison):
        r = json.loads(l)
        po[r["key"]] = r["stage"]
    mut = list(csv.DictReader(open(args.mutants)))
    rows = []

    def add(what, paper, got):
        rows.append((what, paper, got, "" if paper is None or not isinstance(got, (int, float)) else f"{got - paper:+d}" if isinstance(got, int) else f"{got - paper:+.1f}"))

    fin = [c for c in cells if c["final"]]
    tb = [c for c in fin if c["cohort"] == "textbook-21"]
    app = [c for c in fin if c["run"] == "desc_spark"]
    lib = [c for c in fin if c["run"] == "desc_lib"]
    bad = lambda c: c["scale"] != "ok" or c["poison"] != "pass" or c["heldout"] != "pass"
    scale_bad = lambda c: c["scale"] != "ok"
    sz = lambda c: sizes[c["run"], c["cell"]]
    st = lambda c, s: sz(c)[s]
    # textbook
    add("textbook (21 variants): final passing cells", 8205, len(tb))
    add("textbook: strict rejects", 84, sum(bad(c) for c in tb))
    add("textbook: fail held-out", 67, sum(c["heldout"] == "fail" for c in tb))
    add("textbook: fail poisoned registers", 16, sum(c["poison"] == "fail" for c in tb))
    add("textbook: fail at the benchmark sizes", 18, sum(scale_bad(c) for c in tb))
    timed = [c for c in tb if sz(c)["small_source"].startswith("timing") and sz(c)["large_source"].startswith("timing")]
    add("textbook: cells with a timing row at both sizes (timed)", 8201, len(timed))
    kinds = lambda cs: collections.Counter(("crash" if "crash" in c["scale"] else "wrong" if "wrong_large" in c["scale"] else
                                            "other " + c["scale"]) for c in cs if scale_bad(c))
    add("textbook: wrong at the benchmark sizes (all cells)", 11, kinds(tb).get("wrong", 0))
    add("textbook: crash at the benchmark sizes (all cells)", 7, kinds(tb).get("crash", 0))
    add("textbook: wrong among timed", 11, kinds(timed).get("wrong", 0))
    add("textbook: crash among timed", 7, kinds(timed).get("crash", 0))
    add("textbook: exceed the 120 s timing limit but correct (ok_slow, timed cells)", 22,
        sum("ok_slow" in (st(c, "small"), st(c, "large")) for c in timed))
    add("textbook: cells never timed on main", 4, len(tb) - len(timed))
    tt = [c for c in fin if c["kernel_set"] == "textbook" and sz(c)["small_source"].startswith("timing") and
          sz(c)["large_source"].startswith("timing") and sz(c)["run"] in ("desc_full", "desc_claude", "desc_thinking", "desc_viac")]
    add("textbook, all timed cells of the four timed runs (not only the 21 variants): exceed 120 s but correct", 22,
        sum("ok_slow" in (st(c, "small"), st(c, "large")) for c in tt))
    # main runs
    main16 = [c for c in fin if c["run"] in ("desc_claude", "desc_full")]
    add("main runs (16 variants): final passing cells", 6643, len(main16))
    f16 = [c for c in main16 if c["heldout"] == "fail"]
    add("main runs: fail held-out", 33, len(f16))
    add("main runs: of these fail at the held-out sizes or seeds", 17, sum(ho[c["run"], c["cell"]]["fail_sizes_or_seeds"] == "1" for c in f16))
    add("main runs: of these fail only misaligned", 16, sum(ho[c["run"], c["cell"]]["fail_misaligned_only"] == "1" for c in f16))
    add("main runs: fail only the NaN guard run", 13, sum(c["heldout_nan_only"] for c in main16))
    # all runs held-out
    allf = [c for c in fin if c["heldout"] == "fail"]
    add("all runs: final passing cells", 20375, len(fin))
    add("all runs: fail held-out", 107, len(allf))
    add("textbook (all six runs): final passing cells", 17413, sum(c["kernel_set"] == "textbook" for c in fin))
    add("textbook (all six runs): fail held-out", 103, sum(c["kernel_set"] == "textbook" and c["heldout"] == "fail" for c in fin))
    add("application: final passing cells", 1993, len(app))
    add("application: fail held-out", 4, sum(c["heldout"] == "fail" for c in app))
    add("library: final passing cells", 969, len(lib))
    add("library: fail held-out", 0, sum(c["heldout"] == "fail" for c in lib))
    add("all runs: fail only the NaN guard run", 27, sum(c["heldout_nan_only"] for c in fin))
    add("all runs: held-out failures on the BLAS-1 kernels", 56, sum(c["kernel"] in BLAS1 for c in allf))
    add("BLAS-1 held-out failures that fail only misaligned", 37,
        sum(c["kernel"] in BLAS1 and ho[c["run"], c["cell"]]["fail_misaligned_only"] == "1" for c in allf))
    # poison
    pf = [c for c in fin if c["poison"] == "fail"]
    # the paper's "16 of 11,173" is the textbook figure of the variants it covers; all six textbook runs and the
    # library and application runs are in the rebuilt total
    add("poisoned registers: failing, textbook-21 variants", 16, sum(c["cohort"] == "textbook-21" for c in pf))
    # application
    app_all = [c for c in cells if c["run"] == "desc_spark" and c["final"]]
    add("application: final passing cells (strict denominators)", 1998, len(app_all))
    add("application: strict rejects", 100, sum(bad(c) for c in app_all))
    add("application: crash at the large size", 96, sum("large:crash" in c["scale"] for c in app_all))
    add("application: fail held-out", 4, sum(c["heldout"] == "fail" for c in app_all))
    add("application: timed (timing rows at both sizes)", 1993, sum(sz(c)["small_source"].startswith("timing") and sz(c)["large_source"].startswith("timing") for c in app_all))
    kimi = [c for c in cells if c["run"] == "desc_spark" and c["model"] == "moonshotai/Kimi-K3" and c["variant"] == c["model"]]
    add("Kimi-K3, application: cells answered of 180", 124, sum(c["state"] == "answered" for c in kimi))
    add("Kimi-K3, application: cells without an answer", 56, sum(c["state"] != "answered" for c in kimi))
    na = collections.Counter(c["kernel"] for c in kimi if c["state"] != "answered")
    add("Kimi-K3, application: no answer on faceflux (spark + ni)", 38, na["spark_faceflux"] + na["ni_faceflux"])
    add("Kimi-K3, application: no answer on weno", 12, na["spark_weno"])
    add("Kimi-K3, application: no answer on riemann", 6, na["spark_riemann"])
    # library
    lib_all = [c for c in cells if c["run"] == "desc_lib" and c["final"]]
    add("library: final passing cells", 970, len(lib_all))
    add("library: crash at the benchmark sizes", 4, sum("crash" in c["scale"] for c in lib_all))
    add("library: wrong at the benchmark sizes", 1, sum("wrong_large" in c["scale"] for c in lib_all))
    add("library: strict rejects", 5, sum(bad(c) for c in lib_all))
    cg = [c for c in cells if c["run"] == "desc_lib" and c["kernel"] == "cg"]
    add("library: cg cells answered of 320", 305, sum(c["state"] == "answered" for c in cg))
    kl = [c for c in cells if c["run"] == "desc_lib" and c["variant"] == "moonshotai/Kimi-K3"]
    add("Kimi-K3, library: cells answered of 80", 65, sum(c["state"] == "answered" for c in kl))
    qw = [c for c in cells if c["run"] == "desc_full" and c["variant"] == "Qwen/Qwen3.8-27B@reasoning-low"]
    qw = qw or [c for c in cells if c["variant"] == "Qwen/Qwen3.8-27B@reasoning-low" and c["kernel_set"] == "textbook"]
    add("Qwen3.8-27B (reasoning), textbook: cells without an answer", 9, sum(c["state"] != "answered" for c in qw))
    vis = [m for m in mut if m["set"] != "renamed"]
    add("faulty variants: total", 131, len(vis))
    add("faulty variants: missed by the visible tests", 11, sum(m["visible"] == "False" for m in vis))
    with open(args.out, "w") as f:
        f.write("# Rebuilt results against the numbers in the paper text\n\n| statement | paper | rebuilt | difference |\n|---|---|---|---|\n")
        for r in rows:
            f.write(f"| {r[0]} | {r[1]:,} | {r[2]:,} | {r[3]} |\n")
        f.write("\nDifferent rows: " + str(sum(1 for r in rows if r[3] not in ("", "+0", "+0.0"))) + f" of {len(rows)}.\n")
    print(open(args.out).read())


if __name__ == "__main__":
    main()
