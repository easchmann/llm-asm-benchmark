#!/usr/bin/env python3
"""Write ref.c, L0.txt, hand.S and mutants/*.S of the hydro kernels from hydro/ports.

ref.c   the port without comments, the function renamed ref_<name>
L0.txt  ref.c without includes and without the function's signature line (body dedented)
hand.S  gcc -O1 -march=x86-64-v3 -fno-math-errno -fno-asynchronous-unwind-tables -S of ref.c with the
        function named <name>, as the existing hand.S were made
        (static helpers marked inline so that hand.S calls no function)
mutants one small C edit each, compiled like hand.S, plus one callee-saved register clobber
        (or, if hand.S uses all of them, a store into the first input array)
usage: python3 hydro/make_kernels.py [kernel ...]"""
import os
import re
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
DESC = os.path.join(HERE, "..", "kernels", "desc")
HAND_FLAGS = ["-O1", "-march=x86-64-v3", "-fno-math-errno", "-fno-asynchronous-unwind-tables"]
CALLEE_SAVED = ["rbx", "rbp", "r12", "r13", "r14", "r15"]

# kernel: [(mutant name, text in the port, replacement)]; per kernel, where it applies: a wrong constant,
# a wrong stencil or guard offset, and a missing branch (monotonicity reset, HLLE path, floor)
MUTANTS = {
    "spark_flattening": [
        ("no_neighbour_min", "for (long ii = i - 1; ii <= i + 1; ii++)", "for (long ii = i; ii <= i; ii++)"),
        ("compression_test_reversed", "if (Q(ii + 1, VELX) < Q(ii - 1, VELX))", "if (Q(ii + 1, VELX) > Q(ii - 1, VELX))"),
        ("z_without_gamma", "double z = ad / (Q(ii, GAMC) * Q(ii, PRES));", "double z = ad / Q(ii, PRES);"),
        ("wrong_constant", "double f = (0.85 - beta) / (0.85 - 0.75);", "double f = (0.8 - beta) / (0.8 - 0.75);"),
        ("wrong_guard_offset", "#define G 3", "#define G 2"),
    ],
    "ni_flattening": [
        ("centred_compression_test", "if (Q(i + 1, VELX) < Q(i, VELX))", "if (Q(i + 1, VELX) < Q(i - 1, VELX))"),
        ("missing_zero_clamp", "        a = a > 0.0 ? a : 0.0;\n", ""),
        ("one_sided_wide_difference", "double dp2 = Q(i + 2, PRES) - Q(i - 2, PRES);",
         "double dp2 = Q(i + 2, PRES) - Q(i, PRES);"),
        ("wrong_constant", "double a = (0.85 - b) / 0.10;", "double a = (0.85 - b) / 0.15;"),
        ("wrong_guard_offset", "#define G 2", "#define G 3"),
    ],
    "spark_weno": [
        ("no_extremum_check", "            if ((up - s2) * (s2 - um) <= 0.0) {\n                up = s2;\n                um = s2;\n            }\n", ""),
        ("plus_face_uses_minus_weights", "            a1 = 0.1 * b1;  a2 = 0.6 * b2;  a3 = 0.3 * b3;",
         "            a1 = 0.3 * b1;  a2 = 0.6 * b2;  a3 = 0.1 * b3;"),
        ("no_pressure_floor", "        if (qp[7 * i + PRES] < smallpres) qp[7 * i + PRES] = smallpres;\n", ""),
        ("wrong_stencil_offset", "double s3 = Q(i + 1, v), s4 = Q(i + 2, v);", "double s3 = Q(i + 1, v), s4 = Q(i + 1, v);"),
        ("wrong_guard_offset", "#define G 2", "#define G 3"),
    ],
    "spark_riemann": [
        ("one_sided_shock_flag", "if (hybrid && (shock[f] || shock[f + 1]))", "if (hybrid && shock[f + 1])"),
        ("energy_flux_without_pressure", "FL[4] = (UL[4] + pL) * uL;", "FL[4] = UL[4] * uL;"),
        ("vacuum_faces_not_zeroed", "for (v = 0; v < 5; v++) F[v] = 0.0;\n            continue;",
         "for (v = 0; v < 5; v++) F[v] = 0.0;"),
        ("no_hlle_path", "if (hybrid && (shock[f] || shock[f + 1]))", "if (0 && hybrid && (shock[f] || shock[f + 1]))"),
        ("left_state_from_wrong_cell", "const double *L = qp + 7 * f, *R", "const double *L = qp + 7 * (f + 1), *R"),
        ("energy_without_half", "UL[4] = 0.5 * rL * u2L + L[RHOE];", "UL[4] = rL * u2L + L[RHOE];"),
    ],
    "spark_shockdetect": [
        ("no_density_guard", "sqrt(Q(i, GAMC) * Q(i, PRES) / (r > tiny ? r : tiny))", "sqrt(Q(i, GAMC) * Q(i, PRES) / r)"),
        ("pressure_test_without_half", "gradp >= 0.5 * minp", "gradp >= minp"),
        ("centre_only_minimum", "for (long ii = i - 1; ii <= i + 1; ii++)", "for (long ii = i; ii <= i; ii++)"),
        ("wrong_guard_offset", "#define G 1", "#define G 0"),
    ],
    "spark_cfldt": [
        ("no_dbl_max_for_zero", "return maxrate != 0.0 ? cfl / maxrate : DBL_MAX;", "return cfl / maxrate;"),
        ("signed_velocity", "double u = c[VELX] < 0 ? -c[VELX] : c[VELX];", "double u = c[VELX];"),
        ("rate_times_dx", "double inv = 1.0 / dx, maxrate = 0.0;", "double inv = dx, maxrate = 0.0;"),
        ("sound_speed_without_gamma", "sqrt(c[GAMC] * c[PRES] / c[DENS])", "sqrt(c[PRES] / c[DENS])"),
        ("first_cell_skipped", "for (long i = 0; i < n; i++)", "for (long i = 1; i < n; i++)"),
    ],
    "spark_rkupdate": [
        ("flux_sign_flipped", "c3 * -(r * (fr[v] - fl[v]))", "c3 * (r * (fr[v] - fl[v]))"),
        ("no_eint_floor", "b[EINT] = smalle > ei ? smalle : ei;", "b[EINT] = ei;"),
        ("c1_c2_swapped", "c1 * u0[v] + c2 * us[v]", "c2 * u0[v] + c1 * us[v]"),
        ("right_face_offset", "fr = flux + 5 * (i + 1);", "fr = flux + 5 * (i + 2);"),
        ("kinetic_energy_without_half", "double ei = e - 0.5 * (vx * vx", "double ei = e - (vx * vx"),
    ],
    "spark_faceflux": [
        ("no_viscosity", "double avisc = cvisc * (d > 0.0 ? d : 0.0);", "double avisc = 0.0 * cvisc * d;"),
        ("no_flattening", "reconstruct(q, c, flattening(q, c), smalldens, smallpres, qm, qp);",
         "reconstruct(q, c, 1.0, smalldens, smallpres, qm, qp);"),
        ("face_states_swapped", "riemann(prevp, qm, hybrid", "riemann(qm, prevp, hybrid"),
        ("no_hlle_path", "riemann(prevp, qm, hybrid && (shock[c] || shock[c + 1]), tiny, F);", "riemann(prevp, qm, 0, tiny, F);"),
        ("no_monotonicity_reset", "        if ((up - s2) * (s2 - um) <= 0.0) {\n            up = s2;\n            um = s2;\n        }\n", ""),
        ("wrong_guard_offset", "#define G 4", "#define G 3"),
    ],
    "ni_faceflux": [
        ("centred_compression_test", "if (Q(i + 1, VELX) < Q(i, VELX))", "if (Q(i + 1, VELX) < Q(i - 1, VELX))"),
        ("viscosity_sign_flipped", "F[v] = F[v] + nu * (ua[v] - ub[v]);", "F[v] = F[v] + nu * (ub[v] - ua[v]);"),
        ("no_density_floor", "    if (qm[DENS] < smalldens) qm[DENS] = smalldens;\n", ""),
        ("no_hlle_path", "riemann(prevp, qm, hybrid && (shock[c] || shock[c + 1]), tiny, F);", "riemann(prevp, qm, 0, tiny, F);"),
        ("no_monotonicity_reset", "        if ((up - s2) * (s2 - um) <= 0.0) {\n            um = s2;\n            up = s2;\n        }\n", ""),
        ("wrong_guard_offset", "#define G 3", "#define G 4"),
    ],
}


def strip_comments(src):
    src = re.sub(r"/\*.*?\*/\n?", "", src, flags=re.S)
    return re.sub(r"\n{3,}", "\n\n", src).lstrip("\n")


def l0(ref, name):
    lines = [l for l in ref.splitlines() if not l.startswith("#include")]
    start = next(i for i, l in enumerate(lines) if re.match(r"(void|double|long) ref_" + name + r"\(", l))
    brace = next(i for i in range(start, len(lines)) if lines[i] == "{")
    assert lines[-1] == "}"
    body = [l[4:] if l.startswith("    ") else l for l in lines[brace + 1:-1]]
    head = "\n".join(lines[:start]).strip("\n")
    return (head + "\n\n" if head else "") + "\n".join(body) + "\n"


def compile_s(c_source, name, out):
    with tempfile.TemporaryDirectory() as tmp:
        path = os.path.join(tmp, f"hand_{name}.c")
        open(path, "w").write(c_source)
        subprocess.run(["gcc", *HAND_FLAGS, "-S", path, "-o", out], check=True, cwd=tmp)


def make(name, ports=os.path.join(HERE, "ports"), mutants=MUTANTS):
    kdir = os.path.join(DESC, name)
    port = open(os.path.join(ports, name + ".c")).read()
    ref = strip_comments(port)
    ref, k = re.subn(r"^((?:void|double|long) )" + name + r"\(", r"\1ref_" + name + "(", ref, flags=re.M)
    assert k == 1, name
    os.makedirs(os.path.join(kdir, "mutants"), exist_ok=True)
    open(os.path.join(kdir, "ref.c"), "w").write(ref)
    open(os.path.join(kdir, "L0.txt"), "w").write(l0(ref, name))
    hand_c = re.sub(r"^static (void|double) ", r"static inline \1 ", ref.replace("ref_" + name + "(", name + "("),
                    flags=re.M)
    hand = os.path.join(kdir, "hand.S")
    compile_s(hand_c, name, hand)
    for old in os.listdir(os.path.join(kdir, "mutants")):
        os.remove(os.path.join(kdir, "mutants", old))
    for mutant, a, b in mutants[name]:
        assert hand_c.count(a) == 1, (name, mutant)
        compile_s(hand_c.replace(a, b), name, os.path.join(kdir, "mutants", mutant + ".S"))
    asm = open(hand).read()
    # a callee-saved register the function never touches, else a store into the first input array
    reg = next((r for r in CALLEE_SAVED if "%" + r not in asm and "%" + r + "d" not in asm), None)
    insn, mutant = (f"\tmovq\t$0, %{reg}", f"clobbers_{reg}") if reg else ("\tmovq\t$0, (%rsi)", "modifies_input")
    assert asm.count(f"\n{name}:\n") == 1
    open(os.path.join(kdir, "mutants", mutant + ".S"), "w").write(asm.replace(f"\n{name}:\n", f"\n{name}:\n{insn}\n", 1))
    print(f"{name}: ref.c L0.txt hand.S, {len(mutants[name]) + 1} mutants")


if __name__ == "__main__":
    for kernel in sys.argv[1:] or MUTANTS:
        make(kernel)
