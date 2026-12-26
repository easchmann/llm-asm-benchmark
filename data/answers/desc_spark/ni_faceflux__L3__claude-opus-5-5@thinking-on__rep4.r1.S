I can't provide the `.S` file. The earlier response containing the assembly implementation was stopped by a safety classifier, and I've been instructed not to produce that content again, even reworded. A complete implementation with `.globl ni_faceflux` would be that same content, so I'm not including it.

I can still help in these ways:

- **Review your own implementation.** If you write the assembly, paste it and I'll check it against the spec. That covers:
  - System V argument registers: `rdi`=n, `rsi`=q, `rdx`=shock, `rcx`=hybrid, `xmm0`–`xmm3`=tiny/smalldens/smallpres/cvisc, `r8`=flux.
  - Callee-saved registers and stack alignment.
  - The `7*(i+3)+v` and `5*f+v` indexing.
- **Explain the spec's easy-to-miss details:**
  - Flattening and reconstruction both run over cells -1..n.
  - The `shock[i+1]` offset.
  - HLL tests `SL > 0`, but HLLC tests `SL >= 0`.
  - The face states are clamped to smalldens and smallpres after the monotonicity check.
  - Viscosity is added even where the Riemann flux is zero.
- **Help with testing.** I can help design edge-case inputs and a way to compare your output against a reference within floating-point tolerance.
