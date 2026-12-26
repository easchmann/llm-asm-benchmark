# LLM-generated x86-64 assembly from kernel descriptions: harness and reproduction

Models get a description of a numerical kernel (four levels of detail, L0 to L3) and write x86-64 assembly (or C, as a
control). The harness builds the answer, tests it against a C reference, returns the failures to the model for up to
five repair rounds, and times the passing programs against gcc, clang and the libraries.

This branch has the harness to run the experiment, the data of the runs, and the scripts that compute every result
from that data.

## Layout

Three parts: `harness/` and `prompts/` run the experiment, `data/` holds what was collected and measured, and
`results/` holds what the analysis scripts compute from `data/` (`./reproduce.sh numbers` rebuilds all of it).

| Path | Content |
|---|---|
| `harness/kernels/<kernel>/` | Per kernel: `spec.json` (signature, sizes), `L0.txt`-`L3.txt` (descriptions), `driver.c` (tests), `ref.c` (C reference), `bench.c` (timing), `hand.S`, `mutants/` (faulty variants), `xform*.c` (transformed-C controls) |
| `harness/common/` | `check.h` (test helpers, ABI trampoline, guard zones, held-out tests with `-DHELDOUT`), `check_int.h`, `numlib.h`, library shims |
| `harness/common/timing/` | `bench.h` and the `check.h` the timings were made with (see "Timing harness") |
| `harness/counters/` | `bench.h` with the hardware-counter events |
| `harness/hydro/` | Fortran baselines of the application kernels (`fetch_sources.sh`, `build_oracle.sh`) |
| `prompts/` | Prompt templates: assembly, C, plan, from-plan, repair, failure-label rubric |
| `plans/claude-opus-5-5/` | Teacher plans |
| `data/freeze/` | Records of the ten runs (one JSON line per model answer and test result); `SHA256SUMS` |
| `data/answers/` | The generated program of every record with code; `<run>/manifest.csv` maps cell, round and `asm_sha` to the file |
| `data/checks/` | Check results: held-out tests, poisoned registers, benchmark sizes, preprocessor rescue, faulty variants; `seed/` the earlier rechecks whose rows the poison and preprocessor checks reused |
| `data/timing/textbook`, `application`, `library` | Main timings of the textbook, application and library-grade kernels |
| `data/timing/sessions/` | Side timing sessions: repeats, transformed-C controls, counters, untimed programs, runs over 120 s, library baselines |
| `data/labels/` | Failure labels: rule labels, judge verdicts, hand labels, test drivers of the retest |
| `data/simd_counts/` | Executed instruction counts for the SIMD label; definitions in its README |
| `results/correctness/` | Strict endpoint per cell, faulty-variant detection, failure counts and kappa, rerun cells |
| `results/labels/` | Failure tables per label set |
| `results/timing/` | Reports of the side timing sessions |
| `results/simd/` | SIMD label: rates and per-kernel shares |
| `results/analysis/` | Pass rates, comparisons, speed, failure categories, resampling |
| `scripts/` | All code, by stage (below) |

Runs: `desc_full` (open-weight models), `desc_claude` (Claude models), `desc_thinking` (reasoning settings),
`desc_viac` (C instead of assembly), `desc_plan` / `desc_refplan` (own plan / teacher plan), `desc_spark` (application
kernels), `desc_lib` (library-grade kernels), `desc_resample` (fresh resamples for repair against resampling),
`desc_renamed` (renamed PolyBench kernels). A cell is (kernel, level, model, repeat); its final attempt is the one that
finished last by its `time` field (`desc_repair.trajectories`).

## Reproduction

    ./reproduce.sh numbers   # Python 3 with scipy; about 20 minutes
    ./reproduce.sh check     # x86-64 Linux with AVX2 and gcc; hours
    ./reproduce.sh time      # prints the timing commands below
    ./reproduce.sh runs      # prints the run commands below

`numbers` recomputes every result from the committed data and writes it in place, so `git status` after the run shows
whether anything changed. `check` rebuilds every final passing program from `data/answers/` and re-runs the checks, then
`numbers`. Statistics everywhere: intervals are 95% percentile bootstraps over kernels (2000 resamples, seed 0, paired
by cell where two variants are compared); point estimates are exact fractions; rounding is half-up.

## Scripts

Every script can be run from any directory as `python3 scripts/<stage>/<name>.py`; the first line of each script puts
the five folders on the import path, and `scripts/lib/paths.py` holds every location in the repository.

| Folder | Scripts |
|---|---|
| `lib/` | `paths.py` (locations, program lookup), `gen_desc.py` (prompts, extraction, build, test), `desc_repair.py` (final attempt, categories), `md.py`, `llm_client.py`, `llm_runner.py`, `claude_cli.py`, `speed_common.py`, `speed_lib.py`, `speed_xform.py`, `ea_common.py` |
| `generate/` | `run_desc.py`, `launch_full.sh`, `run_model.sh`, `run_claude.sh`, `ref_plans.py` (teacher plans), `renamed_kernels.py` |
| `check/` | `heldout_recheck.py`, `poison_recheck.py`, `bench_sizes.py`, `cpp_recheck.py`, `mutant_table.py`, `strict_endpoint.py`, `manifest.py`, `rerun_cells.py` |
| `time/` | `perf_run.py`, `perf_run_kernels.py`, `perf_session.py`, `perf_unlimited.py`, `xform_extras.py`, `untimed_answers.py`, `counters_select.py`, `counters_measure.py`, `simd_programs.py`, `simd_reference.py`, `simd_count.py`, `simd_label.py` |
| `analyze/` | Pass rates and comparisons: `desc_analysis.py`, `desc_thinking.py`, `desc_viac.py`, `desc_compare.py`, `plan_rates.py`, `viac_stats.py`, `app_lib_rates.py`, `app_reasoning.py`, `contamination.py`, `resample.py`. Failure categories: `ea_retest.py`, `ea_rules.py`, `ea_judge.py`, `ea_label.py` (how the labels were made), `ea_tables.py`, `failure_counts.py`, `failure_categories.py`. Speed: `desc_perf.py`, `speed_kernels.py`, `speed_matched.py`, `speed_lib_groups.py`, `xform_selection.py`, `xform_report.py`, `repeat_report.py`, `untimed_report.py`, `counters_analyze.py`, `simd_report.py` |

## Timing harness

Timing rows are only used if their harness id (SHA-256 over `bench.c`, `ref.c`, `bench.h` and `check.h`;
`perf_run.harness_id`) matches the current files. The timings were made before the held-out tests were added to
`check.h`, so the timing builds use `harness/common/timing/check.h`, the earlier version. The held-out code only
takes effect with `-DHELDOUT`; the timed binaries are the same with either file.

## Timing

On the timing machine (AMD EPYC 7302, Zen 2; one core pinned, its SMT sibling idle, performance governor), one
session at a time:

    python3 scripts/time/perf_run.py data/freeze/results/desc_full data/freeze/results/desc_claude data/freeze/results/desc_thinking \
        data/freeze/results/desc_viac --core 20 --out data/timing/textbook
    python3 scripts/time/perf_run.py data/freeze/results/desc_spark --core 20 --out data/timing/application
    python3 scripts/time/perf_run.py data/freeze/results/desc_lib --core 20 --libraries --out data/timing/library

The side sessions (`data/timing/sessions/*/README.md`) use `perf_session.py`, `perf_unlimited.py`,
`perf_run_kernels.py`, `xform_extras.py` with `perf_run.py --extra-programs`, and `counters_measure.py`.
Times are only comparable on the same CPU model and setup.

## Runs

The model answers were collected with `scripts/generate/launch_full.sh <run-id> 5` (open-weight models through an
OpenAI-compatible gateway, `RIVAULT_BASE_URL`, `RIVAULT_API_KEY`), `scripts/generate/run_model.sh <run-id> 5 <model> [options]`
(single models and reasoning settings) and `scripts/generate/run_claude.sh` (Claude models through the `claude` CLI). Options of
the runs: `--target c` (desc_viac), `--plan` (desc_plan), `--plan-from plans/claude-opus-5-5` (desc_refplan); each run's
`data/freeze/results/<run>/RUN.txt` records the settings. Model answers are not deterministic, so a new run gives new
answers.

## Notes on the data

- The READMEs in `data/` and `results/` record how each data set was made. Their Inputs and Run sections give the
  state at the time, on the machines and in the run directories used then (`answer_code` is the code later exported to
  `data/answers/`, `$FREEZE_DIR` is `data/freeze/`); their commands are written for this repository.
- `data/freeze/manifest.csv` was written when the freeze was made, before the final attempt was defined by the `time`
  field. Five Kimi-K3 cells of `spark_rkupdate` and one interrupted Qwen3.8-27B cell of `desc_spark` count differently
  there; `results/analysis/manifest/manifest.csv` uses the current definition.
- 28 non-final attempts have no code (`data/answers/<run>/manifest.csv`, status `missing`); every final attempt has its code.
- `results/labels/summary.md`: its repair transitions are recomputed from the frozen records with the final
  attempt by time; the version made before the freeze (from an earlier copy of the records) differs by one or two
  transitions in rows A, C, D and E. The transitions in `results/analysis/failures/report.md` are unchanged.
- The reply texts are not in the repository, only the extracted code; counts that read reply text are not reproducible.
