#!/usr/bin/env bash
# Reproduce the results from the data in the repository.
#   ./reproduce.sh numbers   every number from data/ into results/ (Python 3 with scipy; about 20 minutes).
#                            Outputs are written in place; `git status` shows changes.
#   ./reproduce.sh check     rebuild and re-test every final passing program into data/checks (x86-64 Linux with
#                            AVX2, gcc; hours), then numbers
#   ./reproduce.sh time      the timing sessions (the timing machine, one pinned core; days; see README.md)
#   ./reproduce.sh runs      how the model answers were collected (model access; not deterministic)
set -euo pipefail
cd "$(dirname "$0")"
export PYTHONHASHSEED=0
R=data/freeze/results     # frozen run records
K=data/checks             # check results
S=data/timing/sessions    # side timing sessions
C=results/correctness
A=results/analysis
py() { echo "+ python3 $*" >&2; python3 "$@"; }

numbers() {
    mkdir -p $C/faulty_variants $A/runs $A/compare $A/speed $A/manifest $A/resample
    # correctness: strict endpoint per cell from the check results, faulty variants, rerun cells, cell manifest
    py scripts/check/strict_endpoint.py --sizes $K/benchmark_sizes/sizes.jsonl --poison $K/poison/recheck.jsonl \
        --heldout $K/heldout/heldout.csv --cpp $K/cpp_recheck/cpp_recheck.jsonl --out $C/strict_endpoint > /dev/null
    py scripts/check/mutant_table.py --in $K/faulty_variants/mutants.jsonl --out $C/faulty_variants > /dev/null
    py scripts/check/rerun_cells.py --out $C/rerun_cells > /dev/null
    py scripts/check/manifest.py --out $A/manifest/manifest.csv
    # pass rates and repair per run; paired comparisons
    for run in desc_full desc_claude desc_thinking desc_viac desc_spark desc_lib desc_plan desc_refplan desc_resample; do
        py scripts/analyze/desc_analysis.py $R/$run > $A/runs/$run.md
    done
    py scripts/analyze/desc_thinking.py $R/desc_full $R/desc_thinking > $A/compare/reasoning_open.md
    py scripts/analyze/desc_thinking.py $R/desc_claude > $A/compare/reasoning_claude.md
    py scripts/analyze/desc_viac.py $R/desc_full $R/desc_viac > $A/compare/c_vs_asm.md
    py scripts/analyze/desc_compare.py $R/desc_full $R/desc_plan > $A/compare/own_plan.md
    py scripts/analyze/desc_compare.py $R/desc_full $R/desc_refplan > $A/compare/teacher_plan.md
    py scripts/analyze/plan_rates.py
    py scripts/analyze/viac_stats.py --json $A/compare/levels_and_sets.json > $A/compare/levels_and_sets.md
    py scripts/analyze/app_lib_rates.py > /dev/null
    py scripts/analyze/app_reasoning.py > /dev/null
    py scripts/analyze/contamination.py --runs $R/desc_full $R/desc_claude --renamed $R/desc_renamed > $A/compare/contamination.md
    py scripts/analyze/resample.py retro > $A/resample/retro.md
    py scripts/analyze/resample.py budget --fresh $R/desc_resample --curves $A/resample/curves.csv > $A/resample/budget.md
    # failure categories: tables per label set (results/labels), counts and kappa, shares
    for set in main new claude; do
        EA_SET=$set py scripts/analyze/ea_tables.py > /dev/null
    done
    py scripts/analyze/failure_counts.py > /dev/null
    py scripts/analyze/failure_categories.py > /dev/null
    # speed
    py scripts/analyze/desc_perf.py $R/desc_full $R/desc_claude $R/desc_thinking $R/desc_viac --perf data/timing/textbook \
        --csv $A/speed/speedup_textbook.csv > $A/speed/textbook.md
    py scripts/analyze/desc_perf.py $R/desc_spark --perf data/timing/application > $A/speed/application.md
    py scripts/analyze/desc_perf.py $R/desc_lib --perf data/timing/library --library data/timing/library > $A/speed/library.md
    py scripts/analyze/speed_kernels.py
    py scripts/analyze/speed_matched.py > /dev/null
    py scripts/analyze/speed_lib_groups.py > $A/speed/lib_groups.md
    py scripts/analyze/xform_selection.py > $A/speed/xform_selection.md
    # side timing sessions
    mkdir -p results/timing/xform results/timing/repeat results/timing/untimed
    py scripts/analyze/xform_report.py $S/xform/perf > results/timing/xform/report.md
    py scripts/analyze/repeat_report.py $S/repeat/run > results/timing/repeat/report.md
    py scripts/analyze/untimed_report.py $S/untimed > results/timing/untimed/report.md
    for d in counters counters_mimo; do
        mkdir -p results/timing/$d
        py -I scripts/analyze/counters_analyze.py --perf $S/$d/perf --sel $S/$d/selection.json \
            --summary results/timing/$d/summary.json > results/timing/$d/counters.md
    done
    # SIMD label from the instruction counts
    W=data/simd_counts
    mkdir -p results/simd
    py scripts/analyze/simd_report.py --endpoint $C/strict_endpoint/strict_endpoint.jsonl --programs $W/programs_in.jsonl \
        --counts $W/counts_large.jsonl --override $W/counts_range.jsonl --fallback $W/counts_small_range.jsonl \
        --out results/simd > /dev/null
}

check() {
    # every final passing program of the eight main runs (from data/answers/), against the current harness
    local runs="$R/desc_full $R/desc_claude $R/desc_thinking $R/desc_viac $R/desc_plan $R/desc_refplan $R/desc_spark $R/desc_lib"
    py scripts/check/heldout_recheck.py $runs --out $K/heldout --jobs 16 --csv $K/heldout/heldout.csv > $K/heldout/heldout.md
    py scripts/check/poison_recheck.py $runs --out $K/poison --jobs 16 > $K/poison/recheck.md
    py scripts/check/cpp_recheck.py $runs --out $K/cpp_recheck --jobs 8 > $K/cpp_recheck/cpp_recheck.md
    py scripts/check/bench_sizes.py --out $K/benchmark_sizes --jobs 14 --long-seconds 14400
    py scripts/check/heldout_recheck.py --mutants --out $K/faulty_variants --jobs 8 > $K/faulty_variants/mutants.md
    numbers
}

case "${1:-}" in
    numbers) numbers ;;
    check) check ;;
    time) sed -n "/^## Timing/,/^## Runs/p" README.md ;;
    runs) sed -n "/^## Runs/,\$p" README.md ;;
    *) sed -n '2,8p' "$0"; exit 1 ;;
esac
