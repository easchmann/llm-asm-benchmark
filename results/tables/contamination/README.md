# Contamination checks: pass rates by kernel source and on the renamed PolyBench kernels

Command (from `scripts/`):

    python3 contamination.py --runs $FREEZE_DIR/results/desc_full $FREEZE_DIR/results/desc_claude --renamed ../results/desc_renamed > ../results/tables/contamination/report.md

Inputs: the frozen records of `desc_full` and `desc_claude` (16 variants, textbook kernels) and the call records of
`results/desc_renamed` (renamed and restructured variants of six PolyBench kernels, `scripts/renamed_kernels.py`; this
run is not part of the freeze and has no checksum). Cells without an answer are left out. Pass rate on the visible
tests. CIs: bootstrap over kernels (resampled within each group), 2000 resamples, seed 0, percentile.

Not reproducible from the repository: how often the models name PolyBench in their replies or reasoning. That count
reads the reply text (`--raw`), which the call records do not contain; the report shows it as 0/0.
