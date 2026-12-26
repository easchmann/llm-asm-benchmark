#!/usr/bin/env python3
"""Generate the riemann-only oracles from the face-flux sources (output goes to hydro/build).

spark: hy_rk_getFaceFlux.F90 (expanded) without the reconstruction, floor and viscosity
       loop nests, renamed hy_rk_getFaceFlux_riemann; scratch arrays become INOUT so the
       caller supplies scr_uPlus/scr_uMinus.
newimpl: the face-loop body of hy_getFaceFlux.F90-mc from the face-state assembly up to
       the viscosity, without the per-face floors, spliced into ni_oracle.F90-mc (and into
       further templates given after the output directory, e.g. ni_perf.F90-mc)."""
import re
import sys
from pathlib import Path

RECON = r"^\s*do k = limits\(LOW,KAXIS,stage\)-1\*ks, limits\(HIGH,KAXIS,stage\)\+1\*ks\s*$"
FACE = r"^\s*do k = limits\(LOW,KAXIS,stage\), limits\(HIGH,KAXIS,stage\)\+1\*ks\s*$"


def find(lines, pattern, start=0):
    hits = [i for i in range(start, len(lines)) if re.match(pattern, lines[i])]
    if not hits:
        sys.exit(f"extract.py: pattern not found: {pattern}")
    return hits


def nest_end(lines, start):
    """Index one past the loop nest that opens at lines[start]."""
    depth = 0
    for i in range(start, len(lines)):
        s = lines[i].strip().lower()
        if re.match(r"do\b", s):
            depth += 1
        elif re.match(r"(enddo|end do)\b", s):
            depth -= 1
            if depth == 0:
                return i + 1
    sys.exit("extract.py: unbalanced loop nest")


def spark(src, dst):
    lines = src.read_text().splitlines()
    recon = find(lines, RECON)
    face = find(lines, FACE)
    assert len(recon) == 2 and len(face) == 2, (recon, face)
    assert nest_end(lines, recon[0]) <= recon[1] and nest_end(lines, recon[1]) <= face[0]
    visc_end = nest_end(lines, face[1])
    assert "avisc" in "\n".join(lines[face[1]:visc_end])
    out = lines[:recon[0]] + lines[nest_end(lines, recon[1]):face[1]] + lines[visc_end:]
    text = "\n".join(out) + "\n"
    text, k = re.subn(r"^((?:end )?subroutine) hy_rk_getFaceFlux\b", r"\1 hy_rk_getFaceFlux_riemann",
                      text, flags=re.M)
    assert k == 2, k
    text, k = re.subn(r"intent\(OUT\) :: scr_rope, scr_flux, scr_uPlus, scr_uMinus",
                      "intent(INOUT) :: scr_rope, scr_flux, scr_uPlus, scr_uMinus", text)
    assert k == 1
    dst.write_text(text)


def newimpl(src, template, dst):
    lines = src.read_text().splitlines()
    a = [i for i, l in enumerate(lines) if "@hy_assembleFaceStates(" in l]
    b = [i for i, l in enumerate(lines) if "@hy_addFaceViscosity(" in l]
    assert len(a) == 1 and len(b) == 1 and a[0] < b[0]
    body = [l for l in lines[a[0]:b[0]] if "@hy_repairHydroState(" not in l]
    assert len(body) == b[0] - a[0] - 1
    text = template.read_text()
    assert text.count("!@RIEMANN_FACE@") == 1
    dst.write_text(text.replace("!@RIEMANN_FACE@", "\n".join(body)))


if __name__ == "__main__":
    spark_src, ni_src, template, out, *more = map(Path, sys.argv[1:])
    spark(spark_src, out / "hy_rk_getFaceFlux_riemann.F90")
    for t in [template, *more]:
        newimpl(ni_src, t, out / t.name)
