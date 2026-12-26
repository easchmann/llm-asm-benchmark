# Frozen run records

The model answers of the nine runs (`results/<run>/calls/*.jsonl`, `results/<run>/RUN.txt`), made
read-only on 2026-11-18, checked against the run directories (`freeze_check.txt`), and listed in `manifest.csv`
(`scripts/check/manifest.py`; the seven main runs). The scripts find this folder through `scripts/lib/paths.py`.

Check: `cd data/freeze && sha256sum -c SHA256SUMS`.

The call records are unchanged. Two header lines were reworded after the freeze (the first line of
`results/desc_lib/RUN.txt` and the first and last lines of `SOURCES.txt`); their checksums in `SHA256SUMS` were
updated. The copies of the freeze scripts that sat next to the records were removed. The application-kernel run
(`desc_spark`) was removed later: its records, its rows in `manifest.csv` and its lines in `freeze_check.txt`,
`SOURCES.txt` and `SHA256SUMS` were dropped, and the checksums of those three files updated. The `RUN.txt` files of
`desc_resample` and `desc_renamed`, listed in `SHA256SUMS` but missing here, were added (the copies on `main`, which match the listed checksums).

Added on 2026-12-23: `desc_resample` (repair against resampling, RQ4) and `desc_renamed` (renamed kernels, contamination
check). Their records were copied unchanged; they are byte-identical to the run directories that produced them. Checked
against the run directories (`freeze_check_additions.txt`); source in `SOURCES_additions.txt`. Their checksums were
appended to `SHA256SUMS`; no existing line changed.
