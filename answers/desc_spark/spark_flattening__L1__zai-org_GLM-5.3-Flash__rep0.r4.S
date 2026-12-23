# ---------------------------------------------------------------------------
# void spark_flattening(long n, const double *q, double *flat)
#
# Cell k occupies q[7*(k+3) .. 7*(k+3)+6]:
#   rho=0, u=1, v=2, w=3, p=4, gamma=5, e=6
# Byte address of field f of cell k is  q + 56*k + 168 + 8*f.
#
# For every output cell i (0 <= i < n):
#   m = 1
#   for j = i-1, i, i+1:
#       d1 = |p[j+1] - p[j-1]|
#       d2 = |p[j+2] - p[j-2]|
#       beta = d1 / max(d2, 1e-99)
#       z = d1 / (gamma[j] * p[j])
#       f = max(0, min(1, (0.85 - beta)/(0.85 - 0.75)))
#       if u[j+1] < u[j-1]:
#           f = max(f, min(1, (0.75 - z)/(0.75 - 0.25)))
#       else:
#           f = 1
#       m = min(m, f)
#   flat[i] = m
#
# Operations are done with IEEE doubles in the order given by the
# specification; the slope constants (0.85-0.75) and (0.75-0.25) are
# computed at run time exactly as written.
#
# Inner loop body as macro SBODY(off), where
#   r9 = q + 56*i + 32  and  off = 56*(j - (i-1))  in {0, 56, 112}.
# Relative to r9 (cell base of j minus 80), the required fields are:
#   p[j-2]=+0    p[j-1]=-24  p[j]=+32   p[j+1]=+168  p[j+2]=+144
#   gamma[j]=+40 u[j-1]=-48  u[j+1]=+64
# (all relative to r9 + off)
#
# Uses xmm15 = |x| mask, xmm8 = 0.85, xmm9 = 0.75, xmm10 = 0.85-0.75,
# xmm11 = 0.75-0.25, xmm12 = 1.0, xmm13 = 0.0, xmm14 = 1e-99;
# xmm5 is the running minimum m across the three j's.
# ---------------------------------------------------------------------------

        .intel_syntax noprefix

        .macro SBODY off
        # ---- d1 = |p[j+1] - p[j-1]| ----
        vmovsd    xmm3, [r9+\off+168]       # p[j+1]
        vsubsd    xmm3, xmm3, [r9+\off-24]  # - p[j-1]
        vandpd    xmm3, xmm3, xmm15         # d1
        # ---- d2 = |p[j+2] - p[j-2]|, floored at 1e-99 ----
        vmovsd    xmm1, [r9+\off+144]       # p[j+2]
        vsubsd    xmm1, xmm1, [r9+\off-80]  # - p[j-2]
        vandpd    xmm1, xmm1, xmm15         # d2
        vmaxsd    xmm1, xmm1, xmm14         # max(d2, 1e-99)
        # ---- beta and pressure-based f ----
        vdivsd    xmm2, xmm3, xmm1          # beta
        vsubsd    xmm2, xmm8, xmm2          # 0.85 - beta
        vdivsd    xmm2, xmm2, xmm10         # / (0.85 - 0.75)
        vminsd    xmm2, xmm2, xmm12         # min(1, ...)
        vmaxsd    xmm2, xmm2, xmm13         # f (pressure part)
        # ---- z and velocity-based clamp ----
        vmovsd    xmm6, [r9+\off+40]        # gamma[j]
        vmovsd    xmm7, [r9+\off+32]        # p[j]
        vmulsd    xmm4, xmm6, xmm7          # gamma[j] * p[j]
        vdivsd    xmm4, xmm3, xmm4          # z
        vsubsd    xmm4, xmm9, xmm4          # 0.75 - z
        vdivsd    xmm4, xmm4, xmm11         # / (0.75 - 0.25)
        vminsd    xmm4, xmm4, xmm12         # min(1, ...)
        vmaxsd    xmm2, xmm2, xmm4          # then-branch value: max(f, clamp)
        # ---- select then-branch value or 1.0 ----
        # mask = u[j+1] < u[j-1] (comparison is false for NaN -> else branch)
        vmovsd    xmm6, [r9+\off-48]        # u[j-1]
        vmovsd    xmm7, [r9+\off+64]        # u[j+1]
        vcmpltpd  xmm7, xmm7, xmm6
        # vblendvpd dst, src1, src2, mask : mask bit set -> src2, clear -> src1
        vblendvpd xmm2, xmm12, xmm2, xmm7   # set -> max(f,clamp), clear -> 1
        # ---- m = min(m, f) ----
        vminsd    xmm5, xmm5, xmm2
        .endm

        .text
        .p2align 4
        .globl  spark_flattening
        .type   spark_flattening, @function
spark_flattening:
        # rdi = n, rsi = q, rdx = flat

        # ---- constants ----
        vmovsd    xmm8,  [rip+C085]         # 0.85
        vmovsd    xmm9,  [rip+C075]         # 0.75
        vmovsd    xmm12, [rip+CONE]         # 1.0
        vmovsd    xmm14, [rip+CEPS]         # 1e-99
        vmovsd    xmm0,  [rip+C025]         # 0.25
        vsubsd    xmm10, xmm8, xmm9         # 0.85 - 0.75
        vsubsd    xmm11, xmm9, xmm0         # 0.75 - 0.25
        vpxor     xmm13, xmm13, xmm13       # 0.0
        vmovsd    xmm15, [rip+ABSMASK]      # |x| mask (low quadword)

        # ---- main loop over all i ----
        # r9 = q + 56*i + 32, starting at i = 0
        lea       r9, [rsi+32]
        mov       rcx, rdi
.Lloop:
        vmovapd   xmm5, xmm12               # m <- 1
        SBODY     0                         # j = i-1
        SBODY     56                        # j = i
        SBODY     112                       # j = i+1
        vmovsd    [rdx], xmm5               # flat[i] = m
        add       rdx, 8
        add       r9, 56                    # advance to next i
        dec       rcx
        jnz       .Lloop
        ret
.Lend:
        .size   spark_flattening, .Lend-spark_flattening

        .section .rodata
        .balign 8
ABSMASK:    .quad 0x7fffffffffffffff
C085:       .double 0.85
C075:       .double 0.75
C025:       .double 0.25
CONE:       .double 1.0
CEPS:       .double 1e-99

        .section .note.GNU-stack,"",@progbits
