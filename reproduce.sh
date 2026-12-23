#!/usr/bin/env bash
# Reproduce the results from the data in the repository.
#   ./reproduce.sh numbers   every number from the frozen records, programs, check results, timings and labels
#                            (Python 3 with scipy; minutes). Outputs are written in place; `git status` shows changes.
#   ./reproduce.sh check     rebuild and re-test every final passing program (x86-64 Linux with AVX2, gcc; hours)
#   ./reproduce.sh time      the timing sessions (the timing machine, one pinned core; days; see README.md)
#   ./reproduce.sh runs      how the model answers were collected (model access; not deterministic)
set -euo pipefail
cd "$(dirname "$0")"
export PYTHONHASHSEED=0
R=freeze/results
C=results/rebuild/correctness
T=results/rebuild/timing
A=results/analysis
py() { echo "+ python3 $*" >&2; python3 "$@"; }

numbers() {
    mkdir -p $A/runs $A/compare $A/speed $A/manifest $A/resample
    # correctness: strict endpoint per cell from the check results, faulty variants, failure counts, rerun cells
    py scripts/strict_endpoint.py --sizes $C/benchmark_sizes/sizes.jsonl --poison $C/poison/recheck.jsonl \
        --heldout $C/heldout/heldout.csv --cpp $C/cpp_recheck/cpp_recheck.jsonl --out $C/strict_endpoint > /dev/null
    py scripts/mutant_table.py --in $C/faulty_variants/mutants.jsonl --out $C/faulty_variants > /dev/null
    py scripts/failure_counts.py --errors results/error_analysis --out $C/failure_counts > /dev/null
    py scripts/rerun_cells.py --out $C/rerun_cells > /dev/null
    py scripts/manifest.py --out $A/manifest/manifest.csv
    # pass rates and repair per run; paired comparisons
    for run in desc_full desc_claude desc_thinking desc_viac desc_spark desc_lib desc_plan desc_refplan desc_resample; do
        py scripts/desc_analysis.py $R/$run > $A/runs/$run.md
    done
    py scripts/desc_thinking.py $R/desc_full $R/desc_thinking > $A/compare/reasoning_open.md
    py scripts/desc_thinking.py $R/desc_claude > $A/compare/reasoning_claude.md
    py scripts/desc_viac.py $R/desc_full $R/desc_viac > $A/compare/c_vs_asm.md
    py scripts/desc_compare.py $R/desc_full $R/desc_plan > $A/compare/own_plan.md
    py scripts/desc_compare.py $R/desc_full $R/desc_refplan > $A/compare/teacher_plan.md
    py scripts/plan_rates.py
    py scripts/viac_stats.py --json $A/compare/levels_and_sets.json > $A/compare/levels_and_sets.md
    py scripts/app_lib_rates.py > /dev/null
    py scripts/app_reasoning.py > /dev/null
    py scripts/contamination.py --runs $R/desc_full $R/desc_claude --renamed $R/desc_renamed > $A/compare/contamination.md
    py scripts/resample.py retro > $A/resample/retro.md
    py scripts/resample.py budget --fresh $R/desc_resample --curves $A/resample/curves.csv > $A/resample/budget.md
    # failure categories (labels in results/error_analysis)
    py scripts/failure_categories.py > /dev/null
    (cd scripts && EA_SET=main py ea_tables.py > /dev/null)
    # speed
    py scripts/desc_perf.py $R/desc_full $R/desc_claude $R/desc_thinking $R/desc_viac --perf results/perf \
        --csv $A/speed/speedup_textbook.csv > $A/speed/textbook.md
    py scripts/desc_perf.py $R/desc_spark --perf results/desc_spark/perf > $A/speed/application.md
    py scripts/desc_perf.py $R/desc_lib --perf results/perf_lib --library results/perf_lib > $A/speed/library.md
    py scripts/speed_kernels.py
    (cd scripts && py speed_matched.py > /dev/null)
    (cd scripts && py speed_lib_groups.py > ../$A/speed/lib_groups.md)
    (cd scripts && py xform_selection.py > ../$A/speed/xform_selection.md)
    py scripts/xform_report.py $T/xform/perf > $T/xform/report.md
    py scripts/repeat_report.py $T/repeat/run > $T/repeat/report.md
    py scripts/untimed_report.py $T/untimed > $T/untimed/report.md
    py scripts/histogram_retime.py $T/histogram/retime/perf > $T/histogram/retime/report.md
    for d in counters counters_mimo; do
        py -I scripts/counters_analyze.py --perf $T/$d/perf --sel $T/$d/selection.json > $T/$d/counters.md
    done
    # vectorisation label (from the instruction counts in results/simd_label/work)
    W=results/simd_label/work
    py scripts/simd_report.py --endpoint $C/strict_endpoint/strict_endpoint.jsonl --programs $W/programs_in.jsonl \
        --counts $W/counts_large.jsonl --override $W/counts_range.jsonl --fallback $W/counts_small_range.jsonl \
        --out results/simd_label > /dev/null
}

check() {
    # every final passing program of the eight main runs (from answers/), against the current harness
    local runs="$R/desc_full $R/desc_claude $R/desc_thinking $R/desc_viac $R/desc_plan $R/desc_refplan $R/desc_spark $R/desc_lib"
    py scripts/heldout_recheck.py $runs --out $C/heldout --jobs 16 --csv $C/heldout/heldout.csv > $C/heldout/heldout.md
    py scripts/poison_recheck.py $runs --out $C/poison --jobs 16 > $C/poison/recheck.md
    py scripts/cpp_recheck.py $runs --out $C/cpp_recheck --jobs 8 > $C/cpp_recheck/cpp_recheck.md
    py scripts/bench_sizes.py --out $C/benchmark_sizes --jobs 14 --long-seconds 14400
    py scripts/heldout_recheck.py --mutants --out $C/faulty_variants --jobs 8 > $C/faulty_variants/mutants.md
    py scripts/heldout_repeat.py --endpoint $C/strict_endpoint/strict_endpoint.jsonl --heldout $C/heldout/heldout.csv \
        --out $C/heldout_repeat
    numbers
}

case "${1:-}" in
    numbers) numbers ;;
    check) check ;;
    time) sed -n "/^## Timing/,/^## Runs/p" README.md ;;
    runs) sed -n "/^## Runs/,$p" README.md ;;
    *) sed -n '2,8p' "$0"; exit 1 ;;
esac
