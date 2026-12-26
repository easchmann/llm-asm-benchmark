# ---------------------------------------------------------------------------
# void spark_flattening(long n, const double *q, double *flat)
#
# Cell k occupies q[7*(k+3) .. 7*(k+3)+6]:
#   density=0, u=1, v=2, w=3, p=4, gamma=5, e=6
# Byte address of field f of cell k is  q + 56*k + 168 + 8*f.
#
# For every output cell i:
#   m = 1
#   for j = i-1, i, i+1:
#       d1 = |p[j+1] - p[j-1]|
#       d2 = |p[j+2] - p[j-2]|
#       beta = d1 / max(d2, 1e-99)
#       z = d1 / (gamma[j] * p[j])
#       f = max(0, min(1, (0.85 - beta)/(0.85 - 0.75)))
#       when u[j+1] < u[j-1],  f = max(f, min(1, (0.75 - z)/(0.75 - 0.25)))
#       otherwise f = 1
#       m = min(m, f)
#   flat[i] = m
#
# All operations are done with IEEE doubles in the exact order given by
# the specification (the slope constants 0.85-0.75 and 0.75-0.25 are
# evaluated at run time exactly as written).
#
# Main loop is vectorized with AVX/AVX2 over 4 consecutive i values:
# flat[i0..i0+3] = min(F(i0-1), F(i0), F(i0+1)) computed lane-wise.
# A scalar tail handles the remaining n mod 4 cells.
#
# The file is written in Intel syntax (noprefix), assembled by GAS.
# ---------------------------------------------------------------------------

        .intel_syntax noprefix

        # ------------------------------------------------------------
        # FVEC basereg : processes j for 4 consecutive i's at once.
        #   \basereg must equal q + 56*j + 88  (= &p[j-2]).
        # Offsets from that base (bytes):
        #   p[j-2]=0, p[j-1]=56, p[j]=112, p[j+1]=168, p[j+2]=224
        #   gamma[j]=120, u[j-1]=32, u[j+1]=144
        # Uses: ymm0 = accumulator m (in/out), ymm1-7 scratch,
        #       ymm8=0.85, ymm9=0.75, ymm10=0.85-0.75, ymm11=0.75-0.25,
        #       ymm12=1.0, ymm13=0.0, ymm14=1e-99, ymm15=|x| mask
        # ------------------------------------------------------------
        .macro FVEC basereg
        vmovupd   ymm1, [\basereg]          # p[j-2]
        vmovupd   ymm2, [\basereg+224]      # p[j+2]
        vsubpd    ymm2, ymm2, ymm1
        vandpd    ymm2, ymm2, ymm15         # d2 = |p[j+2]-p[j-2]|
        vmaxpd    ymm2, ymm2, ymm14         # max(d2, 1e-99)
        vmovupd   ymm3, [\basereg+56]       # p[j-1]
        vmovupd   ymm4, [\basereg+168]      # p[j+1]
        vsubpd    ymm4, ymm4, ymm3
        vandpd    ymm4, ymm4, ymm15         # d1 = |p[j+1]-p[j-1]|
        vmovapd   ymm5, ymm4                # copy of d1
        vdivpd    ymm4, ymm4, ymm2          # beta
        vsubpd    ymm4, ymm8, ymm4          # 0.85 - beta
        vdivpd    ymm4, ymm4, ymm10         # /(0.85 - 0.75)
        vminpd    ymm4, ymm4, ymm12         # min(1, ...)
        vmaxpd    ymm4, ymm4, ymm13         # f = max(0, min(1, ...))
        vmovupd   ymm6, [\basereg+120]      # gamma[j]
        vmovupd   ymm7, [\basereg+112]      # p[j]
        vmulpd    ymm6, ymm6, ymm7          # gamma[j]*p[j]
        vdivpd    ymm5, ymm5, ymm6          # z
        vsubpd    ymm5, ymm9, ymm5          # 0.75 - z
        vdivpd    ymm5, ymm5, ymm11         # /(0.75 - 0.25)
        vminpd    ymm5, ymm5, ymm12         # velocity clamp
        vmovupd   ymm6, [\basereg+32]       # u[j-1]
        vmovupd   ymm7, [\basereg+144]      # u[j+1]
        vcmpltpd  ymm7, ymm7, ymm6          # u[j+1] < u[j-1]  (NaN -> false)
        vmaxpd    ymm4, ymm4, ymm5          # max(f, clamp)
        # vblendvpd dst, src1, src2, mask : mask bit set -> src2, clear -> src1
        vblendvpd ymm4, ymm12, ymm4, ymm7   # set -> max(f,clamp), clear -> 1
        vminpd    ymm0, ymm0, ymm4          # m = min(m, f)
        .endm

        # ------------------------------------------------------------
        # SBODY off : scalar version for one j (tail loop).
        #   r9 = q + 56*(i-1) + 88, \off = 56*(j-(i-1)) in {0,56,112}.
        # Uses xmm0-4,6,7; preserves xmm5 = accumulator m.
        # ------------------------------------------------------------
        .macro SBODY off
        vmovsd    xmm0, [r9+\off+168]       # p[j+1]
        vmovsd    xmm1, [r9+\off+56]        # p[j-1]
        vsubsd    xmm0, xmm0, xmm1
        vandpd    xmm0, xmm0, xmm15         # d1
        vmovapd   xmm3, xmm0
        vmovsd    xmm1, [r9+\off+224]       # p[j+2]
        vmovsd    xmm6, [r9+\off]           # p[j-2]
        vsubsd    xmm1, xmm1, xmm6
        vandpd    xmm1, xmm1, xmm15         # d2
        vmaxsd    xmm1, xmm1, xmm14         # max(d2, 1e-99)
        vmovapd   xmm7, xmm3
        vdivsd    xmm7, xmm7, xmm1          # beta
        vmovapd   xmm2, xmm8
        vsubsd    xmm2, xmm2, xmm7          # 0.85 - beta
        vdivsd    xmm2, xmm2, xmm10
        vminsd    xmm2, xmm2, xmm12
        vmaxsd    xmm2, xmm2, xmm13         # f
        vmovsd    xmm4, [r9+\off+120]       # gamma[j]
        vmovsd    xmm6, [r9+\off+112]       # p[j]
        vmulpd    xmm4, xmm4, xmm6          # gamma[j]*p[j]
        vdivsd    xmm6, xmm3, xmm4          # z
        vmovapd   xmm4, xmm9
        vsubsd    xmm4, xmm4, xmm6          # 0.75 - z
        vdivsd    xmm4, xmm4, xmm11
        vminsd    xmm4, xmm4, xmm12         # velocity clamp
        vmovsd    xmm6, [r9+\off+32]        # u[j-1]
        vmovsd    xmm7, [r9+\off+144]       # u[j+1]
        vcomisd   xmm6, xmm7                # u[j-1] vs u[j+1], NaN -> ja not taken
        ja        1f                        # taken when u[j-1] > u[j+1]
        vmovapd   xmm2, xmm12               # otherwise f = 1
        jmp       2f
1:      vmaxsd    xmm2, xmm2, xmm4          # f = max(f, clamp)
2:      vminsd    xmm5, xmm5, xmm2          # m = min(m, f)
        .endm

        .text
        .p2align 4
        .globl  spark_flattening
        .type   spark_flattening, @function
spark_flattening:
        # rdi = n, rsi = q, rdx = flat

        # ---- constants ----
        vbroadcastsd ymm8,  [rip+C085]      # 0.85
        vbroadcastsd ymm9,  [rip+C075]      # 0.75
        vbroadcastsd ymm12, [rip+CONE]      # 1.0
        vbroadcastsd ymm14, [rip+CEPS]      # 1e-99
        vmovsd    xmm0,  [rip+C025]         # 0.25
        vsubsd    xmm10, xmm8, xmm9         # 0.85 - 0.75
        vbroadcastsd ymm10, xmm10
        vsubsd    xmm11, xmm9, xmm0         # 0.75 - 0.25
        vbroadcastsd ymm11, xmm11
        vpxor     ymm13, ymm13, ymm13       # 0.0
        vmovapd   ymm15, [rip+ABSMASK]      # |x| mask

        # ---- vectorized main loop: blocks of 4 cells ----
        mov       rcx, rdi
        shr       rcx, 2                    # number of 4-cell blocks
        lea       r9, [rsi+32]              # base for j=i0-1: q + 56*(i0-1) + 88
        jz        .Ltail_setup
.Lvec:
        vmovapd   ymm0, ymm12               # m <- 1
        FVEC      r9                        # j = i0-1   (r9 = base(i0-1))
        add       r9, 56                    # r9 = base(i0)
        FVEC      r9                        # j = i0
        add       r9, 56                    # r9 = base(i0+1)
        FVEC      r9                        # j = i0+1
        add       r9, 112                   # r9 = base(i0+3) for next block
        vmovupd   [rdx], ymm0
        add       rdx, 32
        dec       rcx
        jnz       .Lvec

.Ltail_setup:
        # here r9 = q + 56*(4k-1) + 88, which is exactly what the tail
        # loop for i = 4k needs (base for j = i-1).
        # ---- scalar tail: remaining n & 3 cells ----
        mov       rcx, rdi
        and       rcx, 3
        jz        .Ldone
.Ltail:
        vmovapd   xmm5, xmm12               # m <- 1
        SBODY     0                         # j = i-1
        SBODY     56                        # j = i
        SBODY     112                       # j = i+1
        vmovsd    [rdx], xmm5
        add       rdx, 8
        add       r9, 56                    # r9 = base for next i's j = i-1
        dec       rcx
        jnz       .Ltail
.Ldone:
        vzeroupper
        ret
.Lend:
        .size   spark_flattening, .Lend-spark_flattening

        .section .rodata
        .balign 32
ABSMASK:    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
            .quad 0x7fffffffffffffff, 0x7fffffffffffffff
C085:       .double 0.85
C075:       .double 0.75
C025:       .double 0.25
CONE:       .double 1.0
CEPS:       .double 1e-99

        .section .note.GNU-stack,"",@progbits
