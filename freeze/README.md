# Frozen run records

The model answers of the ten runs the paper uses (`results/<run>/calls/*.jsonl`, `results/<run>/RUN.txt`), made
read-only on 2026-11-18 with `scripts/freeze.sh`, checked with `scripts/freeze_check.py` (`freeze_check.txt`), and
listed in `manifest.csv` (`scripts/manifest.py`; the eight main runs). Every script that reads the frozen records takes this folder from
`FREEZE_DIR` and falls back to `freeze/` in the repository.

Check: `cd freeze && sha256sum -c SHA256SUMS`.

The call records are unchanged. Two header lines were reworded after the freeze (the first line of
`results/desc_lib/RUN.txt` and the first and last lines of `SOURCES.txt`); their checksums in `SHA256SUMS` were
updated. The copies of the freeze scripts that sat next to the records were removed; they are in `scripts/`.

Added on 2026-12-23: `desc_resample` (repair against resampling, RQ4) and `desc_renamed` (renamed kernels, contamination
check). Their records were copied unchanged; they are byte-identical to the run directories that produced them. Checked
with `scripts/freeze_check.py` (`freeze_check_additions.txt`); source in `SOURCES_additions.txt`. Their checksums were
appended to `SHA256SUMS`; no existing line changed.
