#!/usr/bin/env python3
# JSON lines for perf_run.py --extra-programs: every transformed-C program (kernels/desc/*/xform.c, xform_uj.c) built
# with gcc -O3 -march=native, gcc -O3 -march=native -ffast-math and clang -O3 -march=native
# usage: python3 scripts/xform_extras.py > extras.jsonl   (prints the kernel list on stderr)
import glob
import json
import os
import sys

DESC = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "kernels", "desc")
BUILDS = {"gcc-O3-native": ["gcc", "-O3", "-march=native"],
          "gcc-O3-native-fastmath": ["gcc", "-O3", "-march=native", "-ffast-math"],
          "clang-O3-native": ["clang", "-O3", "-march=native"]}

kernels = set()
for path in sorted(glob.glob(os.path.join(DESC, "*", "xform*.c"))):
    kernel = os.path.basename(os.path.dirname(path))
    name = os.path.basename(path)[:-2]
    kernels.add(kernel)
    for build, cmd in BUILDS.items():
        print(json.dumps({"kernel": kernel, "variant": f"{name}-{build}", "file": path, "cmd": cmd}))
print(" ".join(sorted(kernels)), file=sys.stderr)
