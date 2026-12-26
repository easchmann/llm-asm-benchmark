#!/usr/bin/env python3
# Run a built test program with resource limits (run_binary, used by scripts/lib/gen_desc.py).

import os
import subprocess


def _sandbox_preexec(cpu_s, mem_kb, out_kb):
    """Set resource limits on the calling process (the test program started next inherits them).

      cpu_s   - CPU seconds (RLIMIT_CPU)
      mem_kb  - address space in KiB (RLIMIT_AS)
      out_kb  - largest output file in KiB (RLIMIT_FSIZE)
    The hard limits of address space and file size are raised to unlimited first, then all
    three soft limits are set. Errors are ignored. Returns None."""
    import resource
    r_soft = {"t": cpu_s, "v": mem_kb * 1024, "f": out_kb * 1024}
    w = {"t": resource.RLIMIT_CPU, "v": resource.RLIMIT_AS, "f": resource.RLIMIT_FSIZE}
    for key in ("v", "f"):
        try:
            resource.setrlimit(w[key], (resource.RLIM_INFINITY, resource.RLIM_INFINITY))
        except (ValueError, OSError):
            pass  # best effort — don't fail the run because we couldn't raise the hard limit
    for key, lim in w.items():
        try:
            resource.setrlimit(lim, (r_soft[key], r_soft[key]))
        except (ValueError, OSError):
            pass  # best effort — don't fail the run because we couldn't sandbox


def run_binary(exe, out_path, err_log, timeout=15, cpu=30, mem_mb=4000, out_kb=1000):
    """Run exe with stdout to out_path and stderr appended to err_log.

    Before the run, _sandbox_preexec sets on the calling process (and so on exe): `cpu` seconds
    of CPU time, `mem_mb` MiB of address space and `out_kb` MiB of output file size (both
    arguments are multiplied by 1024 twice). gen_desc.py starts one process per cell, so the
    limits end with that process. The wall-time limit is `timeout` seconds.
    Returns (returncode, timed_out); a wall-time timeout returns (124, True)."""
    if os.path.exists(out_path):
        os.remove(out_path)
    try:
        import resource  # noqa: F401  (probe only)
    except ImportError:
        # non-POSIX without resource: no sandbox possible, run unsandboxed
        try:
            with open(out_path, "w") as outf, open(err_log, "a") as errf:
                proc = subprocess.run([exe], stdin=subprocess.DEVNULL, stdout=outf,
                                      stderr=errf, timeout=timeout)
            return proc.returncode, False
        except subprocess.TimeoutExpired:
            with open(err_log, "a") as errf:
                errf.write("\n[run timed out after %ss]\n" % timeout)
            return 124, True
    preexec = _sandbox_preexec(cpu, mem_mb * 1024, out_kb * 1024)
    try:
        with open(out_path, "w") as outf, open(err_log, "a") as errf:
            proc = subprocess.run([exe], stdin=subprocess.DEVNULL, stdout=outf,
                                  stderr=errf, timeout=timeout, preexec_fn=preexec)
        return proc.returncode, False
    except subprocess.TimeoutExpired:
        with open(err_log, "a") as errf:
            errf.write("\n[run timed out after %ss]\n" % timeout)
        return 124, True
