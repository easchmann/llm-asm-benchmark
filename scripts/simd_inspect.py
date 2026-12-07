#!/usr/bin/env python3
# executed instruction mix of one program: the most executed instructions with their class, for hand inspection
# usage: python3 scripts/simd_inspect.py KERNEL SOURCE_FILE [--size large] [--top 14]

import argparse
import os
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import simd_count as c
import simd_label as L
from perf_run import function_name


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("kernel")
    ap.add_argument("source")
    ap.add_argument("--size", default="large")
    ap.add_argument("--top", type=int, default=14)
    a = ap.parse_args()
    w = tempfile.mkdtemp(prefix="simd_inspect_")
    harness = c.Harness(os.path.join(w, "h"))
    h, obj, err = c.assemble(a.source, w)
    exe, mp, cg = os.path.join(w, "exe"), os.path.join(w, "map"), os.path.join(w, "cg")
    subprocess.run(["gcc", *harness.objects(a.kernel), obj, "-o", exe, "-lm", f"-Wl,-Map={mp}"], check=True)
    subprocess.run(["valgrind", "--tool=callgrind", "--dump-instr=yes",
                    f"--callgrind-out-file={cg}", exe, a.size, "check"], capture_output=True)
    counts = c.read_callgrind(cg, exe)
    insns = L.disassemble(exe)
    classes = L.classify(insns, a.kernel in L.INTEGER_KERNELS)
    ranges = c.read_map(mp, obj)
    rows = [(counts[addr], classes.get(addr, ("",))[0], mnemonic, ops) for addr, mnemonic, ops in insns
            if counts.get(addr) and any(lo <= addr < hi for lo, hi in ranges)]
    inside = {addr: counts[addr] for addr, *_ in insns if counts.get(addr) and any(lo <= addr < hi for lo, hi in ranges)}
    print(h, L.weighted(classes, inside))
    for n, kind, m, ops in sorted(rows, key=lambda r: -r[0])[:a.top]:
        print(f"{n:>12} {kind:7} {m} {ops}")


if __name__ == "__main__":
    main()
