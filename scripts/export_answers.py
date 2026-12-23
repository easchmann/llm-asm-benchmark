#!/usr/bin/env python3
# Generated programs of the frozen runs: copies the code file of every frozen record that has an asm_sha from the run
# directories that produced it (<source>/results/<run>/code/<cell>.r<round>.S or .c) into OUT/<run>/, keeping only
# files whose content matches the record's asm_sha, and writes OUT/<run>/manifest.csv (one row per record with an
# asm_sha), OUT/SHA256SUMS and OUT/summary.md.
# A code file holds the extracted answer with trailing whitespace stripped and one newline added (gen_desc.save), so
# the content is compared as stored, without the final newline, and fully right-stripped.
# A record whose file was later overwritten (same cell and round answered again) has no matching file; its code is then
# extracted again from the saved reply (<source>/results/<run>/raw/[<sub>/]<cell>.r<round>.txt) with
# gen_desc.extract_asm / extract_c, kept if it matches (status raw) and stored exactly as extracted, so that its
# SHA-256 prefix equals asm_sha. Otherwise the status is missing.
# usage: python3 scripts/export_answers.py --sources "$HOME/llm-asm-*" --out answers [--dry-run]
import argparse
import collections
import csv
import glob
import hashlib
import json
import os
import shutil
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from desc_repair import trajectories  # noqa: E402
from gen_desc import DESC, extract_asm, extract_c, load_records, sha  # noqa: E402

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FREEZE = os.environ.get("FREEZE_DIR", os.path.join(REPO, "freeze"))
RUNS = ["desc_full", "desc_claude", "desc_viac", "desc_thinking", "desc_spark", "desc_lib", "desc_plan", "desc_refplan",
        "desc_resample", "desc_renamed"]


def matches(text, want):
    return want in (sha(text), sha(text[:-1] if text.endswith("\n") else text), sha(text.rstrip()))


def from_raw(run_dirs, base, kernel, want):
    name = json.load(open(os.path.join(DESC, kernel, "spec.json")))["name"]
    for d in run_dirs:
        for path in [os.path.join(d, "raw", base + ".txt")] + sorted(glob.glob(os.path.join(d, "raw", "*", base + ".txt"))):
            if not os.path.exists(path):
                continue
            reply = open(path, errors="surrogateescape").read()
            for extract, ext in ((extract_asm, ".S"), (extract_c, ".c")):
                code, _ = extract(reply, name)
                if code is not None and matches(code, want):
                    return code, base + ext
    return None


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--sources", required=True, help="glob of the worktrees that ran the experiments")
    p.add_argument("--out", required=True)
    p.add_argument("--runs", nargs="+", default=RUNS)
    p.add_argument("--dry-run", action="store_true", help="count only, copy nothing")
    a = p.parse_args()
    sources = sorted(d for d in glob.glob(a.sources) if os.path.isdir(d))
    summary, sums = [], []
    for run in a.runs:
        records = load_records(os.path.join(FREEZE, "results", run))
        final = {id(rounds[-1]) for rounds in trajectories(records).values()}
        code_dirs = [os.path.join(s, "results", run, "code") for s in sources]
        code_dirs = [d for d in code_dirs if os.path.isdir(d)]
        out_dir = os.path.join(a.out, run)
        if not a.dry_run:
            os.makedirs(out_dir, exist_ok=True)
        rows, count, written = [], collections.Counter(), {}
        cache = {}
        for r in records:
            want = r.get("asm_sha")
            if not want:
                continue
            base = f"{r['cell']}.r{r['round']}"
            found = None
            for d in code_dirs:
                for ext in (".S", ".c"):
                    path = os.path.join(d, base + ext)
                    if path not in cache:
                        cache[path] = open(path, errors="surrogateescape").read() if os.path.exists(path) else None
                    if cache[path] is not None and matches(cache[path], want):
                        found = (path, base + ext)
                        break
                if found:
                    break
            recovered = None if found else from_raw([os.path.dirname(d) for d in code_dirs], base, r["kernel"], want)
            is_final = id(r) in final
            status = "matched" if found else "raw" if recovered else "missing"
            count[status] += 1
            if is_final:
                count[status + " final"] += 1
            name = ""
            if found or recovered:
                name = found[1] if found else recovered[1]
                if written.get(name, want) != want:
                    # the same cell and round answered again with other code: keep both, this one under its hash
                    stem, ext = os.path.splitext(name)
                    name = f"{stem}.{want}{ext}"
                    count["renamed"] += 1
                if name not in written:
                    written[name] = want
                    if not a.dry_run:
                        dst = os.path.join(out_dir, name)
                        if found:
                            shutil.copyfile(found[0], dst)
                        else:
                            with open(dst, "w", errors="surrogateescape") as f:
                                f.write(recovered[0])
            rows.append({"cell": r["cell"], "round": r["round"], "time": r.get("time"), "asm_sha": want,
                         "stage": r.get("stage"), "final": int(is_final), "status": status, "file": name})
        if not a.dry_run:
            with open(os.path.join(out_dir, "manifest.csv"), "w", newline="") as f:
                w = csv.DictWriter(f, fieldnames=list(rows[0]))
                w.writeheader()
                w.writerows(rows)
        print(f"{run}: {len(rows)} records with code: {count['matched']} code file, {count['raw']} from the reply, "
              f"{count['missing']} missing; final attempts: {count['matched final']} code file, "
              f"{count['raw final']} from the reply, {count['missing final']} missing; {count['renamed']} stored under their hash "
              "(cell and round answered twice)", flush=True)
    if a.dry_run:
        return
    # SHA256SUMS and summary.md cover every run folder in OUT (also those exported by earlier calls), in RUNS order
    present = [r for r in RUNS if os.path.exists(os.path.join(a.out, r, "manifest.csv"))]
    present += sorted(r for r in os.listdir(a.out) if r not in present
                      and os.path.exists(os.path.join(a.out, r, "manifest.csv")))
    for run in present:
        out_dir = os.path.join(a.out, run)
        for name in sorted(os.listdir(out_dir)):
            if name != "manifest.csv":
                h = hashlib.sha256(open(os.path.join(out_dir, name), "rb").read()).hexdigest()
                sums.append(f"{h}  {run}/{name}")
        c = collections.Counter()
        rows = list(csv.DictReader(open(os.path.join(out_dir, "manifest.csv"))))
        for r in rows:
            c[r["status"]] += 1
            if r["final"] == "1":
                c[r["status"] + " final"] += 1
        summary.append((run, len(rows), c["matched"], c["raw"], c["missing"],
                        c["matched final"], c["raw final"], c["missing final"]))
    with open(os.path.join(a.out, "SHA256SUMS"), "w") as f:
        f.write("\n".join(sums) + "\n")
    with open(os.path.join(a.out, "summary.md"), "w") as f:
        f.write("| run | records with code | from code file | from reply | missing | final: code file | final: reply "
                "| final: missing |\n|---|---|---|---|---|---|---|---|\n")
        for row in summary:
            f.write("| " + " | ".join(map(str, row)) + " |\n")


if __name__ == "__main__":
    main()
