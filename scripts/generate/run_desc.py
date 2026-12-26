#!/usr/bin/env python3
# run a matrix of description->asm cells, skipping cells that already finished
# usage: python3 scripts/generate/run_desc.py --run-id desc_pilot --models Qwen/Qwen3.8-27B zai-org/GLM-5.3-Flash \
#            --kernels axpy atax --levels L0 L2 L3 --repeats 2 [--shard name]
# with --shard, this process logs to <run>/calls/<name>.jsonl, so several processes can share one run
# --target c: the model writes C instead of assembly (baseline)
# --thinking on|off with LLM_BACKEND=claude-cli: Claude models through the claude CLI, see scripts/lib/claude_cli.py

import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), d) for d in ("lib", "generate", "check", "time", "analyze")]  # noqa: E401,E702  script folders
import argparse
import itertools
import json
import os
import subprocess
import sys
import time

from desc_repair import trajectories
from gen_desc import C_FLAGS, cell_id, load_records, model_label
import llm_client

from paths import NEW_RUNS, REPO as ROOT  # noqa: E402

GEN = os.path.join(ROOT, "scripts", "lib", "gen_desc.py")


def finished(run_dir, retry_interrupted=False):
    # a cell whose first round got no answer (gateway error) is not finished; with retry_interrupted, neither is a
    # cell whose last try ended on a gateway error in a repair round (it starts again from round 0, and
    # trajectories() keeps the last complete try)
    done = set()
    for r in load_records(run_dir):
        if r.get("stop_reason") == "api_error" and (r.get("round", 0) == 0 or retry_interrupted):
            done.discard(r["cell"])
        elif r.get("stop_reason"):
            done.add(r["cell"])
    return done


def last_record(log):
    if not os.path.exists(log):
        return None
    lines = open(log).read().splitlines()
    return json.loads(lines[-1]) if lines else None


def git(*args):
    return subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True).stdout.strip()


def write_run_txt(run_dir, args):
    lines = [
        f"started: {time.strftime('%Y-%m-%dT%H:%M:%S%z')}",
        f"commit: {git('rev-parse', 'HEAD')}",
        f"dirty: {bool(git('status', '--porcelain', '--untracked-files=no'))}",
        f"host_avx2: {'avx2' in open('/proc/cpuinfo').read()}",
        f"nonce: {not args.no_nonce}",
        f"feedback: {args.feedback}",
        f"start_from: {args.start_from}",
        f"target: {args.target}" + (f" (gcc {' '.join(C_FLAGS)})" if args.target == "c" else ""),
        f"base_model: {args.base_model or ', '.join(args.models)}",
        f"mode: {mode(args)}",
        f"plan_from: {args.plan_from}",
        f"args: {json.dumps(vars(args))}",
    ]
    if llm_client.BACKEND == "claude-cli":
        import claude_cli
        lines += [f"backend: claude-cli {claude_cli.version()} ({claude_cli.CLAUDE}), billing: subscription",
                  f"claude_cli flags: {json.dumps(claude_cli.FLAGS)}, cwd {claude_cli.CWD}, timeout {claude_cli.TIMEOUT}s",
                  f"claude_cli env: {json.dumps(claude_cli.ENV)}, all other CLAUDE*/ANTHROPIC* variables unset except {' '.join(claude_cli.KEEP_ENV)}",
                  "claude_cli thinking: " + ", ".join(f"{m}: {json.dumps(claude_cli.settings(m, args.thinking, args.reasoning_effort)[1])}"
                                                      for m in args.models),
                  f"claude_cli system prompt: {claude_cli.SYSTEM_PROMPT!r}; added by the CLI and not removable: {claude_cli.ADDED_BY_CLI}",
                  "claude_cli: temperature, top_p and seed are fixed by the CLI and cannot be set"]
    with open(os.path.join(run_dir, "RUN.txt"), "a") as f:
        f.write("\n".join(lines) + "\n\n")


def mode(args):
    return "c" if args.target == "c" else "plan" if args.plan else "ref_plan" if args.plan_from else "direct"


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--run-id", default=time.strftime("desc_%Y%m%d_%H%M%S"))
    p.add_argument("--models", nargs="+", required=True)
    p.add_argument("--kernels", nargs="+", required=True)
    p.add_argument("--levels", nargs="+", default=["L0", "L1", "L2", "L3"])
    p.add_argument("--repeats", type=int, default=1)
    p.add_argument("--max-repairs", type=int, default=0)
    p.add_argument("--feedback", default="none")
    p.add_argument("--reasoning-effort", help="e.g. none: passed to the gateway, cells get a separate label")
    p.add_argument("--thinking", choices=["on", "off"], help="needs LLM_BACKEND=claude-cli, cells get a separate label")
    p.add_argument("--target", choices=["asm", "c"], default="asm", help="c: the model writes C, compiled with gcc C_FLAGS")
    p.add_argument("--base-model", help="the model behind an alias such as RiVault/Reasoning-Medium, logged as base_model")
    p.add_argument("--max-errors", type=int, default=5, help="API errors in a row before pausing")
    p.add_argument("--pause", type=int, default=900, help="seconds to wait after --max-errors")
    p.add_argument("--max-pauses", type=int, default=3, help="pauses in a row before stopping")
    p.add_argument("--shard", help="name of this process; logs to <run>/calls/<shard>.jsonl")
    p.add_argument("--temperature", type=float)
    p.add_argument("--seed", type=int, help="same seed for every call")
    p.add_argument("--seed-per-repeat", action="store_true", help="use seed + repeat instead of the same seed")
    p.add_argument("--no-nonce", action="store_true", help="no call-id in prompts and no gateway cache: identical cells send identical requests")
    p.add_argument("--start-from", help="run dir: only cells that failed round 0 there, starting from that reply")
    p.add_argument("--remaining", action="store_true", help="print the number of cells still to do and exit")
    p.add_argument("--retry-interrupted", action="store_true",
                   help="also redo cells whose last try ended on a gateway error in a repair round")
    planning = p.add_mutually_exclusive_group()
    planning.add_argument("--plan", action="store_true", help="ask for an implementation plan before the code")
    planning.add_argument("--plan-from", help="dir with reference plans <kernel>/<level>.txt given to the model instead")
    args = p.parse_args()
    if (args.plan or args.plan_from) and args.start_from:
        p.error("--plan and --plan-from cannot be combined with --start-from")
    if args.target == "c" and (args.plan or args.plan_from):
        p.error("--plan and --plan-from are for assembly, not --target c")
    if args.thinking and llm_client.BACKEND != "claude-cli":
        p.error("--thinking needs LLM_BACKEND=claude-cli")
    if not llm_client.ready():
        sys.exit("set RIVAULT_API_KEY first")
    if args.start_from:
        args.start_from = os.path.abspath(args.start_from)
    if args.plan_from:
        args.plan_from = os.path.abspath(args.plan_from)

    run_dir = os.path.join(NEW_RUNS, args.run_id)
    mixed = ({(r.get("nonce", True), r.get("start_from"), r.get("mode", "direct")) for r in load_records(run_dir)}
             - {(not args.no_nonce, args.start_from, mode(args))})
    if mixed:
        sys.exit(f"{args.run_id} already has cells with other settings (nonce, start_from, mode) {mixed}; use a new --run-id")
    todo = None
    if args.start_from:
        todo = {cell for cell, rounds in trajectories(load_records(args.start_from)).items()
                if rounds[0]["stage"] not in ("pass", "no_answer")}
    done = finished(run_dir, args.retry_interrupted)
    cells = [(repeat, kernel, level, model, cell_id(kernel, level, model_label(model, args.reasoning_effort, args.thinking), repeat))
             for repeat, kernel, level, model in itertools.product(range(args.repeats), args.kernels, args.levels, args.models)]
    cells = [c for c in cells if c[4] not in done and (todo is None or c[4] in todo)]
    if args.remaining:
        print(len(cells))
        return
    log = os.path.join(run_dir, "calls", f"{args.shard}.jsonl") if args.shard else os.path.join(run_dir, "calls.jsonl")
    os.makedirs(os.path.dirname(log), exist_ok=True)
    write_run_txt(run_dir, args)

    errors = pauses = 0
    for repeat, kernel, level, model, cell in cells:
        subprocess.run([sys.executable, GEN, "--kernel", kernel, "--level", level,
                        "--model", model, "--run-dir", run_dir, "--repeat", str(repeat),
                        "--max-repairs", str(args.max_repairs), "--feedback", args.feedback, "--log", log]
                       + (["--no-nonce"] if args.no_nonce else [])
                       + (["--target", args.target] if args.target != "asm" else [])
                       + (["--base-model", args.base_model] if args.base_model else [])
                       + (["--plan"] if args.plan else [])
                       + (["--plan-from", args.plan_from] if args.plan_from else [])
                       + (["--start-from", args.start_from] if args.start_from else [])
                       + (["--reasoning-effort", args.reasoning_effort] if args.reasoning_effort else [])
                       + (["--thinking", args.thinking] if args.thinking else [])
                       + (["--temperature", str(args.temperature)] if args.temperature is not None else [])
                       + (["--seed", str(args.seed + (repeat if args.seed_per_repeat else 0))] if args.seed is not None else []))

        last = last_record(log)
        if last and last["cell"] == cell and last["stage"] == "no_answer":
            errors += 1
        else:
            errors = pauses = 0
        if errors >= args.max_errors:
            if pauses >= args.max_pauses:
                sys.exit(f"{errors} API errors in a row after {pauses} pauses, stopping. "
                         "Run the same command again to resume.")
            pauses += 1
            print(f"{errors} API errors in a row, pausing {args.pause}s ({pauses}/{args.max_pauses})")
            time.sleep(args.pause)
            errors = 0

    print(f"\nanalysis: python3 scripts/analyze/desc_analysis.py {run_dir}")


if __name__ == "__main__":
    main()
