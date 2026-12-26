#!/bin/bash
# Build the Fortran oracles (Spark and NewImpl) into hydro/build/<variant>/liboracle.a.
# Variants: O2 = the site's FFLAGS_OPT, O0 = the same with -O0 (the site's FFLAGS_TEST).
# Also holds the timing variants of the wrappers (spark_perf.F90, ni_perf.F90-mc; see hydro/fortran_shim.c).
# Needs hydro/src from fetch_sources.sh.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=$HERE/src
GEN=$HERE/build/gen
[ -d "$SRC/spark1d" ] || { echo "run hydro/fetch_sources.sh first" >&2; exit 1; }
FFLAGS_OPT=$(make -s -f - print <<<"include $SRC/flashx/sites/supercomp/Makefile.h
print: ; @echo \$(FFLAGS_OPT)")
mkdir -p "$GEN"
python3 "$HERE/oracle/extract.py" "$SRC/spark1d/hy_rk_getFaceFlux.F90" \
    "$SRC/newimpl/hy_getFaceFlux.F90-mc" "$HERE/oracle/ni_oracle.F90-mc" "$GEN" \
    "$HERE/oracle/ni_perf.F90-mc"
python3 - "$SRC/newimpl" "$GEN" <<'PY'
import sys
from pathlib import Path
ni, gen = map(Path, sys.argv[1:])
sys.path.insert(0, str(ni))
import macro_expand as m
defs = [ni / f for f in ["hydro_layout.ini", "hydro_helpers.ini", "update_helpers.ini",
                         "diagnostic_helpers.ini", "driver_helpers.ini"]]
e = m.MacroExpander(m.load_macros(defs))
for name in ["hy_getFaceFlux", "hy_updateSolution", "hy_shockDetect", "hy_computeDt"]:
    m.expand_file(ni / (name + ".F90-mc"), gen / (name + ".f90"), e)
for name in ["ni_oracle", "ni_perf"]:
    m.expand_file(gen / (name + ".F90-mc"), gen / (name + ".f90"), e)
PY
SPARK="$HERE/oracle/stubs.F90 $SRC/spark1d/Hydro_data.F90 $SRC/spark1d/hy_rk_interface.F90
       $SRC/spark1d/hy_rk_getFlatteningLimiter.F90 $SRC/spark1d/hy_rk_shockDetect.F90
       $SRC/spark1d/hy_rk_updateSoln.F90 $SRC/spark1d/Hydro_computeDt.F90
       $SRC/spark1d/hy_rk_getFaceFlux.F90 $GEN/hy_rk_getFaceFlux_riemann.F90
       $HERE/oracle/spark_oracle.F90 $HERE/oracle/spark_perf.F90"
NI="$GEN/hy_getFaceFlux.f90 $GEN/hy_updateSolution.f90 $GEN/hy_shockDetect.f90
    $GEN/hy_computeDt.f90 $GEN/ni_oracle.f90 $GEN/ni_perf.f90"
for v in O2 O0; do
    flags=${FFLAGS_OPT/-O2/-$v}
    out=$HERE/build/$v; mkdir -p "$out"; rm -f "$out"/*.o "$out"/*.mod "$out"/liboracle.a; cd "$out"
    for f in $SPARK; do gfortran $flags -cpp -I"$SRC/spark1d" "$f"; done
    for f in $NI; do gfortran $flags "$f"; done
    ar rcs liboracle.a *.o
    echo "$v: gfortran $flags" > flags.txt
done
echo "oracles built: $HERE/build/O2/liboracle.a $HERE/build/O0/liboracle.a"
