#!/usr/bin/env python3
# executed packed / scalar compute instructions of programs, inside the requested function only
# builds each program like perf_run.py (gcc -c of the answer, bench.c + ref.c with gcc -O2, link with -lm), runs it under
# callgrind (--dump-instr=yes; by default everything is collected and only the instructions inside the text sections of the
# answer's object file count, because --toggle-collect=<function> needs an STT_FUNC symbol with a size) at one benchmark size in the harness's `check` mode (one
# call of the function on the benchmark input) and weights the opcode table of simd_label.py with the executed counts
# usage: python3 scripts/time/simd_count.py --programs FILE.jsonl --out counts.jsonl [--size large] [--jobs 8]
#   FILE.jsonl: one object per line with kernel, file (assembly or C source) and label (free text)
# results: one line per (hash, kernel, size) in --out; programs with a result are skipped on a rerun

import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), d) for d in ("lib", "generate", "check", "time", "analyze")]  # noqa: E401,E702  script folders
import argparse
import concurrent.futures
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import threading

from desc_perf import simd_profile
from gen_desc import C_FLAGS, KERNELS
from perf_run import BASELINES, STRIP, TIMING_INC, function_name, harness_id
from simd_label import INTEGER_KERNELS, classify, disassemble, weighted

TIMEOUT = 3600
NUMBER = re.compile(r"^(\+|-)?(\d+)$")


def sh(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)


class Harness:
    def __init__(self, root):
        self.root, self.lock, self.done = root, threading.Lock(), {}

    def objects(self, kernel):
        with self.lock:
            if kernel not in self.done:
                d = os.path.join(self.root, kernel)
                os.makedirs(d, exist_ok=True)
                objs = []
                for src in ("bench.c", "ref.c"):
                    obj = os.path.join(d, src[:-2] + ".o")
                    subprocess.run(["gcc", "-O2", *TIMING_INC, "-c", os.path.join(KERNELS, kernel, src),
                                    "-o", obj], check=True, capture_output=True)
                    objs.append(obj)
                self.done[kernel] = objs
            return self.done[kernel]


def assemble(src, work, flags=None, defines=()):
    obj = os.path.join(work, "x.o")
    if flags is None:
        flags = ["gcc", *C_FLAGS] if src.endswith(".c") else ["gcc"]
    r = sh([*flags, *defines, "-c", src, "-o", obj])
    if r.returncode:
        return None, None, r.stderr[-1500:]
    stripped = os.path.join(work, "s.o")
    subprocess.run(["objcopy", *STRIP, obj, stripped], check=True)
    return hashlib.sha256(open(stripped, "rb").read()).hexdigest()[:16], obj, ""


def read_map(path, obj):
    ranges, lines = [], open(path, errors="replace").read().splitlines()
    for i, line in enumerate(lines):
        if not line.startswith(" ."):
            continue
        parts = line.split()
        if len(parts) == 1 and i + 1 < len(lines):
            parts += lines[i + 1].split()
        if len(parts) >= 4 and parts[3] == obj and parts[0].startswith(".text"):
            ranges.append((int(parts[1], 16), int(parts[1], 16) + int(parts[2], 16)))
    return ranges


def read_callgrind(path, exe):
    names, ob, last, counts = {}, None, 0, {}
    skip_next = False
    for line in open(path, errors="replace"):
        line = line.rstrip("\n")
        if line.startswith(("ob=", "cob=")):
            m = re.match(r"c?ob=\((\d+)\)\s*(.*)", line)
            if m.group(2):
                names[m.group(1)] = m.group(2)
            if line.startswith("ob="):
                ob = names.get(m.group(1))
            continue
        if line.startswith("calls="):
            skip_next = True
            continue
        if not line or not (line[0].isdigit() or line[0] in "+-*"):
            continue
        parts = line.split()
        tok = parts[0]
        if tok == "*":
            addr = last
        elif tok[0] in "+-":
            addr = last + int(tok)
        else:
            addr = int(tok, 16) if tok.startswith("0x") else int(tok)
        last = addr
        if skip_next:
            skip_next = False
            continue
        if ob == exe:
            counts[addr] = counts.get(addr, 0) + int(parts[-1])
    return counts


def count(harness, kernel, src, size, work, flags=None, defines=(), keep=None, collect="range"):
    h, obj, err = assemble(src, work, flags, defines)
    if err or h is None:
        return {"status": "assemble_fail", "detail": err}
    exe, mapfile = os.path.join(work, "exe"), os.path.join(work, "exe.map")
    objs = [*harness.objects(kernel), obj]
    link = sh(["gcc", *objs, "-o", exe, "-lm", f"-Wl,-Map={mapfile}"])
    if link.returncode:
        return {"hash": h, "status": "link_fail", "detail": link.stderr[-1500:]}
    name = function_name(kernel)
    cg = os.path.join(work, "cg.out")
    toggle = [f"--toggle-collect={name}"] if collect == "function" else []
    r = sh(["valgrind", "--tool=callgrind", "--dump-instr=yes", *toggle, f"--callgrind-out-file={cg}",
            exe, size, "check"], timeout=TIMEOUT)
    last = (r.stdout.strip().splitlines() or [""])[-1]
    try:
        run = json.loads(last)
    except ValueError:
        run = {}
    if run.get("status") != "ok" or not os.path.exists(cg):
        tail = [l for l in r.stderr.splitlines() if l.startswith("==") and ("Process terminating" in l or "signal" in l)]
        return {"hash": h, "status": "run_" + str(run.get("status", "fail")), "detail": "; ".join(tail)[:300], "rc": r.returncode}
    counts = read_callgrind(cg, exe)
    insns = disassemble(exe)
    known = {a for a, *_ in insns}
    ranges = read_map(mapfile, obj)
    unknown = [a for a in counts if a not in known]
    inside = {a: n for a, n in counts.items() if any(lo <= a < hi for lo, hi in ranges)}
    if not inside:
        return {"hash": h, "status": "no_count", "detail": "no instruction of the answer's text sections was collected", "collected": sum(counts.values())}
    classes = classify(insns, kernel in INTEGER_KERNELS)
    prof = simd_profile(obj)
    row = {"hash": h, "status": "ok", **weighted(classes, inside), "static_packed": prof["packed"],
           "static_scalar": prof["scalar"], "static_ymm": prof["ymm"], "collected": sum(counts.values()),
           "outside": sum(n for a, n in counts.items() if a not in inside), "unmapped": len(unknown),
           "instructions": sum(inside.values())}
    if keep:
        shutil.copy(exe, keep)
    return row


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--programs", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--size", default="large", choices=["small", "large"])
    ap.add_argument("--jobs", type=int, default=8)
    ap.add_argument("--scratch", default=None)
    ap.add_argument("--collect", default="range", choices=["function", "range"],
                    help="function: callgrind collects inside the symbol only; range: collect everything, keep the instructions inside the answer's text sections (for answers without a function symbol type)")
    a = ap.parse_args()
    programs = [json.loads(l) for l in open(a.programs)]
    done = set()
    if os.path.exists(a.out):
        done = {(r["key"], r["size"]) for r in map(json.loads, open(a.out)) if r.get("status") != "retry"}
    harness = Harness(tempfile.mkdtemp(prefix="simd_harness_", dir=a.scratch))
    lock = threading.Lock()
    todo = [p for p in programs if (p["key"], a.size) not in done]
    print(f"{len(todo)} of {len(programs)} programs to run at the {a.size} size", flush=True)

    def work(p):
        w = tempfile.mkdtemp(prefix="simd_", dir=a.scratch)
        try:
            row = count(harness, p["kernel"], p["file"], a.size, w, p.get("flags"), p.get("defines", ()), collect=a.collect)
        except subprocess.TimeoutExpired:
            row = {"status": "timeout"}
        except Exception as e:
            row = {"status": "error", "detail": repr(e)[:300]}
        finally:
            shutil.rmtree(w, ignore_errors=True)
        row.update({"key": p["key"], "kernel": p["kernel"], "size": a.size, "collect": a.collect})
        with lock:
            with open(a.out, "a") as f:
                f.write(json.dumps(row) + "\n")
        return row

    n = 0
    with concurrent.futures.ThreadPoolExecutor(a.jobs) as pool:
        for row in pool.map(work, todo):
            n += 1
            if n % 100 == 0 or row["status"] != "ok":
                print(n, row["key"], row["status"], row.get("share"), flush=True)


if __name__ == "__main__":
    main()
