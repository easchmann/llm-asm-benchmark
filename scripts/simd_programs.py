#!/usr/bin/env python3
# list of the final passing programs of the textbook cells of the 21 textbook variants (cohort textbook-21) with the path of their code
# usage: python3 scripts/simd_programs.py --endpoint strict_endpoint.jsonl --code answer_code_dir --out programs_in.jsonl [--cohort textbook-21]

import argparse
import glob
import hashlib
import json
import os

from paths import final_file


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--endpoint", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--cohort", default="textbook-21")
    ap.add_argument("--kernel-set", default="textbook")
    a = ap.parse_args()
    n = missing = 0
    with open(a.out, "w") as f:
        for line in open(a.endpoint):
            r = json.loads(line)
            if r["cohort"] != a.cohort or r["kernel_set"] != a.kernel_set or not r["final"]:
                continue
            path = final_file(r["run"], r["cell"])
            if not path:
                missing += 1
                continue
            r["file"] = path
            r["key"] = r["kernel"] + ":" + hashlib.sha256(open(path, "rb").read()).hexdigest()[:16]
            f.write(json.dumps(r) + "\n")
            n += 1
    print(n, "programs,", missing, "without code")


if __name__ == "__main__":
    main()
