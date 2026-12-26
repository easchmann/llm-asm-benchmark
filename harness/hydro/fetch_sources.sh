#!/bin/bash
# Fill hydro/src/ (git-ignored) with pristine Flash-X at the MOL commit and
# expand the Spark sources for a 1D Sod setup.  Never modifies ~/Flash-X-MOL.
set -euo pipefail
FLASHX=${FLASHX:-$HOME/Flash-X-MOL}
COMMIT=${COMMIT:-44188e65b}
SITE=${SITE:-$HOME/UniformMesh/flashx/eval/site}
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=$HERE/src
rm -rf "$SRC"; mkdir -p "$SRC/flashx"
git -C "$FLASHX" archive "$COMMIT" | tar -x -C "$SRC/flashx"
git -C "$FLASHX" rev-parse "$COMMIT" > "$SRC/COMMIT"
mkdir -p "$SRC/flashx/sites/supercomp"
cp "$SITE/Makefile.h" "$SRC/flashx/sites/supercomp/"
cd "$SRC/flashx"
# expanded form of "Sod -auto -1d +spark +nofbs" (the shortcut file is not found from an archive copy)
python3 bin/setup.py --with-library=mpi --with-unit=IO --unit=Grid --gridinterpolation=monotonic Sod --auto --1d \
    --with-unit=physics/Hydro/HydroMain/Spark --nofbs --unit=Grid Grid=UG parallelIO=True FlashAvoidOrrery=True NoLevelwideFluxes=True \
    useAmrexFlashFluxreg=True --site=supercomp --objdir=spark1d > "$SRC/setup.log" 2>&1
ln -s flashx/spark1d "$SRC/spark1d"
ln -s flashx/source/physics/Hydro/HydroMain/Spark/NewImpl "$SRC/newimpl"
echo "sources in $SRC (Flash-X $(cat "$SRC/COMMIT"))"
