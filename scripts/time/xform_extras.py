#!/usr/bin/env python3
# JSON lines for perf_run.py --extra-programs: every transformed-C program (harness/kernels/*/xform.c, xform_uj.c) built
# with gcc -O3 -march=native, gcc -O3 -march=native -ffast-math and clang -O3 -march=native
# usage: python3 scripts/time/xform_extras.py > extras.jsonl   (prints the kernel list on stderr)
import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), d) for d in ("lib", "generate", "check", "time", "analyze")]  # noqa: E401,E702  script folders
import glob
import json
import os
import sys

from paths import KERNELS  # noqa: E402
BUILDS = {"gcc-O3-native": ["gcc", "-O3", "-march=native"],
          "gcc-O3-native-fastmath": ["gcc", "-O3", "-march=native", "-ffast-math"],
          "clang-O3-native": ["clang", "-O3", "-march=native"]}

kernels = set()
for path in sorted(glob.glob(os.path.join(KERNELS, "*", "xform*.c"))):
    kernel = os.path.basename(os.path.dirname(path))
    name = os.path.basename(path)[:-2]
    kernels.add(kernel)
    for build, cmd in BUILDS.items():
        print(json.dumps({"kernel": kernel, "variant": f"{name}-{build}", "file": path, "cmd": cmd}))
print(" ".join(sorted(kernels)), file=sys.stderr)
