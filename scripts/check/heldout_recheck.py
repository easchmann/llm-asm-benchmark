#!/usr/bin/env python3
# offline held-out recheck of passing answers (no model calls; the results never reach the repair loop).
# Every final passing answer is rebuilt twice: against the unchanged drivers (control) and with -DHELDOUT, which
# switches every driver to its held-out size table (unseen sizes: primes, n mod 4 = 0..3, just above 64/128/256/512
# and the L1/L2 sizes, larger sizes with power-of-two row strides; see each driver.c). The held-out binary is run
# four times: seeds 1, 2 and 3 with 64-byte aligned arrays, and seed 1 with every array 8 bytes past the 64-byte
# boundary (HELDOUT_ALIGN=8); a fifth run (seed 1, guard zones filled with 0xFF, i.e. NaN) is reported separately:
# it catches answers that read past an array and use the value. Same sandbox as the harness: 15 s wall time, 30 s CPU, 4 GB, default 8 MB stack.
# usage: python3 scripts/check/heldout_recheck.py RUN_DIR... --out DIR [--jobs 16] > heldout.md
#        a RUN_DIR may be RECORDS_DIR=CODE_DIR (records from a frozen copy without code/, code from the live run dir;
#        the code file must match the record's asm_sha)
#        python3 scripts/check/heldout_recheck.py --mutants --out DIR > mutants.md
# results are cached in DIR/heldout.jsonl (DIR/mutants.jsonl); a later run dir with the same run name and cell
# replaces the earlier one (pass the old desc_lib before the new-models one)

import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), d) for d in ("lib", "generate", "check", "time", "analyze")]  # noqa: E401,E702  script folders
import argparse
import collections
import concurrent.futures
import glob
import json
import os
import subprocess
import tempfile
import hashlib

from desc_analysis import short
from desc_repair import trajectories
from gen_desc import C_FLAGS, COMMON, KERNELS, SIZE_RE, TIMEOUT_SIGNALS, load_records
from md import heading, table
from perf_run import answer_file

CONFIGS = {"seed1": {"HELDOUT_SEED": "1"}, "seed2": {"HELDOUT_SEED": "2"}, "seed3": {"HELDOUT_SEED": "3"},
           "align8": {"HELDOUT_SEED": "1", "HELDOUT_ALIGN": "8"},
           "nanguard": {"HELDOUT_SEED": "1", "HELDOUT_GUARD": "nan"}}
MAIN = ("seed1", "seed2", "seed3", "align8")  # the held-out verdict; nanguard (values read past an array are used)
                                              # is reported separately
TEXTBOOK_HYDRO = ("spark_", "ni_")
LIBRARY = ("cg", "cholesky", "fft", "lu")


def kernel_set(kernel):
    return "spark" if kernel.startswith(TEXTBOOK_HYDRO) else "library" if kernel in LIBRARY else "textbook"


# The harness's limits (llm_runner.run_binary: 30 s CPU, 4,194,304,000 bytes of address space, 1,048,576,000 bytes of
# output), applied by bash in the child only. (llm_runner._sandbox_preexec sets them on the calling process and
# returns None, so a long-lived caller is itself killed after 30 CPU seconds; this recheck runs for an hour.)
SANDBOX = ["bash", "-c", 'ulimit -t 30 -v 4096000 -f 1024000 && exec "$0"']


def run(exe, env, timeout=15):
    out = exe + ".out"
    try:
        with open(out, "w") as f:
            p = subprocess.run(SANDBOX + [exe], stdin=subprocess.DEVNULL, stdout=f, stderr=subprocess.DEVNULL,
                               timeout=timeout, env={**os.environ, **env})
        rc, timed_out = p.returncode, False
    except subprocess.TimeoutExpired:
        rc, timed_out = 124, True
    text = open(out, errors="replace").read()
    os.remove(out)
    sizes = dict(SIZE_RE.findall(text))
    fails = [l for l in text.splitlines() if ": fail " in l]
    if timed_out or (rc < 0 and -rc in TIMEOUT_SIGNALS):
        stage = "timeout"
    elif rc < 0:
        stage = "crash"
    else:
        stage = "pass" if rc == 0 and sizes else "wrong"
    failed = [s for s, v in sizes.items() if v == "fail"]
    return {"stage": stage, "failed_sizes": failed, "passed_sizes": len(sizes) - len(failed),
            "first_failure": fails[0][:200] if fails else None, "signal": -rc if rc < 0 and not timed_out else None}


def check(answer, kernel, tmp):
    """control (original driver) and the four held-out runs of one answer"""
    obj = os.path.join(tmp, "a.o")
    c = answer.endswith(".c")
    r = subprocess.run(["gcc", *(C_FLAGS if c else []), "-c", answer, "-o", obj], capture_output=True, text=True)
    if r.returncode:
        return {"control": {"stage": "build_fail"}}
    kdir = os.path.join(KERNELS, kernel)
    res = {}
    for name, flags in (("control", []), ("heldout", ["-DHELDOUT"])):
        exe = os.path.join(tmp, name)
        r = subprocess.run(["gcc", "-O2", *flags, "-I", COMMON, os.path.join(kdir, "driver.c"),
                            os.path.join(kdir, "ref.c"), obj, "-o", exe, "-lm"], capture_output=True, text=True)
        if r.returncode:
            res[name] = {"stage": "link_fail", "first_failure": r.stderr[:200]}
            continue
        if name == "control":
            res[name] = run(exe, {})
        else:
            for cfg, env in CONFIGS.items():
                res[cfg] = run(exe, env)
    return res


def verdict(res):
    """pass / fail on held-out (the four MAIN configurations pass); None if the control does not pass"""
    if res.get("control", {}).get("stage") != "pass":
        return None
    return all(res.get(cfg, {}).get("stage") == "pass" for cfg in MAIN)


def nan_fail(res):
    return res.get("nanguard", {}).get("stage") != "pass"


def why(res):
    """short reason for a held-out failure: which configurations fail, with what stage"""
    bad = {cfg: res.get(cfg, {}).get("stage", "missing") for cfg in MAIN if res.get(cfg, {}).get("stage") != "pass"}
    if not bad:
        return "NaN guard only: " + res.get("nanguard", {}).get("stage", "missing") if nan_fail(res) else ""
    if set(bad) == set(MAIN):
        kind = "all"
    elif set(bad) == {"align8"}:
        kind = "misaligned only"
    elif "align8" not in bad and len(bad) < 3:
        kind = "some seeds"
    else:
        kind = "/".join(sorted(bad))
    return f"{kind}: {'/'.join(sorted(set(bad.values())))}"


def jobs_pool(todo, task, cache_path, jobs):
    cache = {}
    if os.path.exists(cache_path):
        for l in open(cache_path):
            row = json.loads(l)
            cache[row["key"]] = row
    todo = [t for t in todo if t[0] not in cache]

    def one(t):
        with tempfile.TemporaryDirectory(prefix="heldout_", ignore_cleanup_errors=True) as tmp:
            return {"key": t[0], **task(*t[1:], tmp)}

    with concurrent.futures.ThreadPoolExecutor(jobs) as pool, open(cache_path, "a") as f:
        for row in pool.map(one, todo):
            cache[row["key"]] = row
            f.write(json.dumps(row) + "\n")
            f.flush()
    return cache


def file_hash(*paths):
    h = hashlib.sha256()
    for p in paths:
        h.update(open(p, "rb").read())
    return h.hexdigest()[:12]


def driver_hash(kernel):
    return file_hash(*[os.path.join(KERNELS, kernel, f) for f in ("driver.c", "ref.c")],
                     *sorted(glob.glob(os.path.join(COMMON, "*.h"))))


def same_code(path, want):
    """the code file is the one the record was graded on (gen_desc saves asm.rstrip() + newline, asm_sha = sha(asm)):
    its hash matches with the trailing whitespace the reply had, which is any run of blank lines"""
    text = open(path).read()
    body = text.rstrip()
    wanted = {hashlib.sha256((body + tail).encode()).hexdigest()[:12] for tail in ("",) + tuple("\n" * k for k in range(1, 12))}
    return (want is None or want in wanted or hashlib.sha256(text[:-1].encode()).hexdigest()[:12] == want
            or hashlib.sha256(text.encode()).hexdigest()[:12] == want)


def answers_main(args):
    answers, mismatched = {}, []
    for arg in args.run_dirs:
        d, codes = arg.split("=", 1) if "=" in arg else (arg, arg)
        codes = codes.split(",")
        run_name = os.path.basename(os.path.normpath(d))
        for rounds in trajectories(load_records(d)).values():
            r = rounds[-1]
            if r["stage"] == "pass":
                found = [p for p in (answer_file(c, r) for c in codes) if p]
                path = next((p for p in found if same_code(p, r.get("asm_sha"))), None)
                if found and not path:
                    mismatched.append((run_name, r["cell"]))
                answers[run_name, r["cell"]] = (run_name, r["model"], r["kernel"], r["cell"], path,
                                                rounds[0]["stage"] == "pass")
    answers = sorted(answers.values())
    missing = [a for a in answers if not a[4]]
    # the cache key includes the code's and the driver's hash, so a changed answer or driver is rechecked
    keys = {a: f"{a[0]} {a[3]} {file_hash(a[4])} {driver_hash(a[2])}" for a in answers if a[4]}
    cache = jobs_pool([(keys[a], a[4], a[2]) for a in answers if a[4]], check,
                      os.path.join(args.out, "heldout.jsonl"), args.jobs)
    cache = {a: cache[k] for a, k in keys.items()}

    heading("Passing answers rechecked on held-out tests")
    print("control: rebuilt against the unchanged drivers; held-out: -DHELDOUT size tables, seeds 1-3, and seed 1 "
          "with every array 8 bytes past the 64-byte boundary. An answer fails held-out if any of the four runs "
          "fails. Answers whose control does not pass are left out of the held-out columns.\n")
    if missing:
        print(f"{len(missing)} passing answers have no code file and are not rechecked"
              + (f" ({len(mismatched)} of them because no code file matches the record's asm_sha: "
                 + ", ".join(f"{r} {c}" for r, c in mismatched[:10]) + ")" if mismatched else "") + ".\n")
    groups = collections.defaultdict(list)
    for a in answers:
        if a[4]:
            groups[a[0], kernel_set(a[2]), a[1]].append(a)
    rows, lost = [], []
    for (run_name, kset, model), xs in sorted(groups.items()):
        v = [verdict(cache[a]) for a in xs]
        ctl = sum(x is not None for x in v)
        bad = [a for a, x in zip(xs, v) if x is False]
        nan_only = [a for a, x in zip(xs, v) if x is True and nan_fail(cache[a])]
        lost += bad + nan_only
        align_only = sum(1 for a in bad if all(cache[a].get(c, {}).get("stage") == "pass"
                                               for c in ("seed1", "seed2", "seed3")))
        rows.append([f"{short(model)} ({run_name})", kset, len(xs), ctl, ctl - len(bad), len(bad),
                     f"{100 * len(bad) / ctl:.1f}%" if ctl else "-", len(bad) - align_only, align_only,
                     len(nan_only), len(bad) + len(nan_only)])
    table(["model (run)", "kernels", "passing answers", "pass again (control)", "pass held-out", "fail held-out",
           "share", "of these fail at held-out sizes/seeds", "of these fail only misaligned", "fail NaN guard only",
           "fail held-out or NaN guard"], rows)

    heading("Held-out failures by how the answer passed")
    print("Does repair against the visible tests produce answers that fail more often on held-out tests?\n")
    how = collections.defaultdict(lambda: [0, 0, 0])
    for a in answers:
        if a[4] and (x := verdict(cache[a])) is not None:
            for key in ((kernel_set(a[2]), a[5]), ("all", a[5])):
                how[key][0] += 1
                how[key][1] += x is False
                how[key][2] += x is False or nan_fail(cache[a])
    table(["kernels", "passed", "answers", "fail held-out", "share", "fail held-out or NaN guard", "share"],
          [[k, "first try" if first else "after repair", n, f, f"{100 * f / n:.2f}%", g, f"{100 * g / n:.2f}%"]
           for (k, first), (n, f, g) in sorted(how.items(), key=lambda t: (t[0][0], not t[0][1]))])

    if args.csv:
        import csv
        with open(args.csv, "w", newline="") as f:
            w = csv.writer(f)
            w.writerow(["run", "model", "kernel_set", "kernel", "level", "cell", "passed", "control", "heldout",
                        "fail_sizes_or_seeds", "fail_misaligned_only", "fail_nanguard_only", "first_failure"])
            for a in answers:
                res = cache.get(a, {}) if a[4] else {}
                x = verdict(res) if a[4] else None
                seeds_bad = any(res.get(c, {}).get("stage") != "pass" for c in ("seed1", "seed2", "seed3"))
                first = next((res[c] for c in CONFIGS if c in res and res[c].get("stage") != "pass"), {})
                w.writerow([a[0], a[1], kernel_set(a[2]), a[2], a[3].split("__")[1], a[3],
                            "first try" if a[5] else "after repair",
                            res.get("control", {}).get("stage", "no code") if a[4] else "no code",
                            "" if x is None else "pass" if x else "fail",
                            int(x is False and seeds_bad), int(x is False and not seeds_bad),
                            int(x is True and nan_fail(res)), (first.get("first_failure") or first.get("stage") or "")])

    heading("Held-out failures by kernel")
    per_k = collections.defaultdict(lambda: [0, 0, 0])
    for a in answers:
        if a[4] and (x := verdict(cache[a])) is not None:
            per_k[a[2]][0] += 1
            per_k[a[2]][1] += x is False
            per_k[a[2]][2] += x is True and nan_fail(cache[a])
    table(["kernel", "set", "passing answers (control)", "fail held-out", "share", "fail NaN guard only"],
          [[k, kernel_set(k), n, f, f"{100 * f / n:.1f}%", g] for k, (n, f, g) in sorted(per_k.items())])

    heading("Control mismatches (passed in the run, not when rebuilt)")
    table(["run", "cell", "control"], [[a[0], a[3], cache[a].get("control", {}).get("stage")]
                                       for a in answers if a[4] and verdict(cache[a]) is None])

    heading("Answers that fail held-out")
    rows = []
    for a in sorted(lost):
        res = cache[a]
        first = next((res[c] for c in CONFIGS if c in res and res[c].get("stage") != "pass"), {})
        rows.append([a[0], a[3], "first try" if a[5] else "after repair", why(res),
                     " ".join(first.get("failed_sizes") or [])[:60],
                     (first.get("first_failure") or "").replace("|", "/")[:120]])
    table(["run", "cell", "passed", "fails", "failing sizes (first failing run)", "first failure"], rows)


def mutant_check(path, kernel, tmp):
    res = check(path, kernel, tmp)
    return res


def mutants_main(args):
    todo = []
    for kdir in sorted(glob.glob(os.path.join(KERNELS, "*", "hand.S"))):
        kernel = os.path.basename(os.path.dirname(kdir))
        todo.append((f"{kernel} hand", kdir, kernel))
        for m in sorted(glob.glob(os.path.join(KERNELS, kernel, "mutants", "*.S"))):
            todo.append((f"{kernel} {os.path.basename(m)[:-2]}", m, kernel))
    cache = jobs_pool(todo, mutant_check, os.path.join(args.out, "mutants.jsonl"), args.jobs)
    heading("Known good code and mutants against the original and the held-out drivers")
    rows = []
    for key, _, kernel in todo:
        res = cache[key]
        ctl = res.get("control", {}).get("stage")
        held = "pass" if verdict({**res, "control": {"stage": "pass"}}) else why(res)
        rows.append([kernel, kernel_set(kernel), key.split()[1], ctl, held, res.get("nanguard", {}).get("stage")])
    table(["kernel", "set", "program", "original driver", "held-out driver", "NaN guard"], rows)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("run_dirs", nargs="*")
    p.add_argument("--out", required=True)
    p.add_argument("--jobs", type=int, default=16)
    p.add_argument("--mutants", action="store_true", help="check hand.S and every mutant instead of answers")
    p.add_argument("--csv", help="also write one row per passing answer to this file")
    args = p.parse_args()
    os.makedirs(args.out, exist_ok=True)
    mutants_main(args) if args.mutants else answers_main(args)


if __name__ == "__main__":
    main()
