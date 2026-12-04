#!/usr/bin/env python3
"""Recover the code of every answer in a frozen set of call records.

The frozen records (results/<run>/calls/*.jsonl) hold, per round, the hash of the extracted code (asm_sha) but not the
reply text. The reply text is read from the saved replies (results/<run>/raw/<cell>.r<round>.txt) of the working
copies given with --sources, the code is extracted from it with the harness's own extractor (gen_desc.extract_asm, or
extract_c for records of mode "c"), and the result is accepted only if sha(code) equals the record's asm_sha.

Rules
- One output row per record. A record without asm_sha must give no code (extract_reason says why).
- A saved reply is accepted for a record if the extracted code hashes to the record's asm_sha. Replies are tried in the
  order of --sources; the first one that matches is used. status: ok (matched), no_reply (no saved reply in any source),
  mismatch (replies exist, none gives the recorded hash), unexpected_code / unexpected_none (no asm_sha in the record
  but the extractor finds code / asm_sha is set but the extractor finds none).
- Old code files (results/<run>/code/<cell>.r<round>.S|.c) are compared with the code extracted from the verified
  reply: the harness wrote asm.rstrip()+"\\n", so a file is a match if it equals that text (the recorded hash covers
  the code before stripping, which is why the file's own hash differs when the reply ended in blank lines). Where the
  reply is not verified, the file is compared by hash only. code_file: match, mismatch, absent. Several sources may
  hold a file for the same name (a later attempt can overwrite it): match if any of them matches.
- Several records can share cell and round (a retried attempt). The file <cell>.r<round>.<ext> holds the code of the
  record that finished last by its time field; the other versions are written as <cell>.r<round>.<sha>.<ext> so that
  nothing is lost. The extension is .c for mode "c", else .S.
- Final answers are not chosen here; see scripts/desc_repair.trajectories (final attempt = finished last by time).

usage: python3 scripts/answer_code.py --freeze DIR --runs desc_full ... --sources WORKTREE... --out DIR
"""

import argparse
import collections
import csv
import glob
import hashlib
import json
import os

from gen_desc import DESC, extract_asm, extract_c, load_records, sha


def tag(r):
    return f"{r['cell']}.r{r['round']}"


def matches_file(text, want):
    """a code file written by gen_desc (asm.rstrip() + newline) belongs to the record with this hash"""
    return any(hashlib.sha256(t.encode()).hexdigest()[:12] == want for t in (text, text[:-1], text.rstrip()))


def extract(reply, r):
    return (extract_c if r.get("mode") == "c" else extract_asm)(reply, kernel_name(r))


NAMES = {}


def kernel_name(r):
    """the function name the extractor looks for: spec.json 'name' of the kernel"""
    k = r["kernel"]
    if k not in NAMES:
        NAMES[k] = json.load(open(os.path.join(DESC, k, "spec.json")))["name"]
    return NAMES[k]


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--freeze", required=True, help="dir with results/<run>/calls")
    p.add_argument("--runs", nargs="+", required=True)
    p.add_argument("--sources", nargs="+", required=True, help="working copies whose results/<run>/raw and code are read")
    p.add_argument("--out", required=True)
    args = p.parse_args()

    rows = []
    for run in args.runs:
        records = load_records(os.path.join(args.freeze, "results", run))
        latest = {}
        for r in records:
            k = tag(r)
            if k not in latest or r["time"] >= latest[k]["time"]:
                latest[k] = r
        outdir = os.path.join(args.out, "code", run)
        os.makedirs(outdir, exist_ok=True)
        for r in records:
            want = r.get("asm_sha")
            row = {"run": run, "cell": r["cell"], "round": r["round"], "time": r["time"], "stage": r["stage"],
                   "mode": r.get("mode"), "asm_sha": want or "", "status": "", "source": "", "code_file": "",
                   "file": ""}
            if r["stage"] == "no_answer":
                row["status"] = "no_answer"
                rows.append(row)
                continue
            replies = [(s, os.path.join(s, "results", run, "raw", tag(r) + ".txt")) for s in args.sources]
            replies = [(s, f) for s, f in replies if os.path.exists(f)]
            good, seen = None, False
            for s, f in replies:
                code, how = extract(open(f, errors="surrogateescape").read(), r)
                seen = True
                if (code is None and want is None) or (code is not None and sha(code) == want):
                    good = (s, code)
                    break
            if want is None:
                row["status"] = ("no_reply" if not replies else "ok" if good else "unexpected_code")
            elif good:
                row["status"] = "ok"
            else:
                row["status"] = "no_reply" if not replies else "mismatch"
            if good:
                row["source"] = good[0]
                if good[1] is not None:
                    ext = ".c" if r.get("mode") == "c" else ".S"
                    name = tag(r) + ("" if latest[tag(r)] is r else "." + want) + ext
                    with open(os.path.join(outdir, name), "w", errors="surrogateescape") as f:
                        f.write(good[1].rstrip() + "\n")
                    row["file"] = name
            if want:
                old = [os.path.join(s, "results", run, "code", tag(r) + e) for s in args.sources for e in (".S", ".c")]
                old = [o for o in old if os.path.exists(o)]
                texts = [open(o, errors="surrogateescape").read() for o in old]
                state = [t == good[1].rstrip() + "\n" if good and good[1] is not None else matches_file(t, want)
                         for t in texts]
                row["code_file"] = "absent" if not old else "match" if any(state) else "mismatch"
            rows.append(row)

    with open(os.path.join(args.out, "answers.csv"), "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0]))
        w.writeheader()
        w.writerows(rows)
    c = collections.Counter((r["run"], r["status"]) for r in rows)
    for k, v in sorted(c.items()):
        print(*k, v)
    c = collections.Counter((r["run"], r["code_file"]) for r in rows if r["code_file"])
    for k, v in sorted(c.items()):
        print("code file", *k, v)


if __name__ == "__main__":
    main()
