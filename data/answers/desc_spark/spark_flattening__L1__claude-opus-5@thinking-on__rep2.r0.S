/* spark_flattening: SPARK-style flattening coefficient
 *
 * void spark_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * q holds cells -3 .. n+2, 7 doubles per cell:
 *   0: density, 1: u_x, 2: u_y, 3: u_z, 4: pressure, 5: gamma, 6: eint
 *   value v of cell i is at q[7*(i+3)+v]  ->  byte offset 56*(i+3) + 8*v
 *
 * For every cell j we need only f(j); flat[i] = min(f(i-1), f(i), f(i+1))
 * because f(j) is always in [0,1] (so the initial m = 1 never wins).
 * f(-1) .. f(n) are all computable from the guard cells, so the values are
 * produced once each and carried in a 3-deep rolling register window.
 *
 * Requires AVX (128-bit VEX only, no AVX-512).
 */

        .text
        .globl  spark_flattening
        .type   spark_flattening, @function

/* ---------------------------------------------------------------------------
 * COMPF <k>:  compute f(j) into %xmm<k>, where %rax points at cell j
 *             (i.e. %rax = q + 56*(j+3)).
 *
 * Constant registers (set up by the prologue, never clobbered here):
 *   %xmm8  = abs mask (0x7fffffffffffffff x2)
 *   %xmm9  = 1.0
 *   %xmm10 = 0.85
 *   %xmm11 = 0.85 - 0.75   (computed at run time, bit-identical to the
 *                           compiler's constant folding of (0.85-0.75))
 *   %xmm12 = 0.75
 *   %xmm13 = 1e-99
 *   %xmm14 = 0.0
 *   %xmm15 = 0.5           (= 0.75 - 0.25, exact)
 *
 * Scratch: %xmm0..%xmm4
 * -------------------------------------------------------------------------*/
        .macro  COMPF k
        /* d1 = |p[j+1] - p[j-1]| */
        vmovsd    88(%rax), %xmm0               /* p[j+1] */
        vsubsd    -24(%rax), %xmm0, %xmm0       /* p[j+1] - p[j-1] */
        vandpd    %xmm8, %xmm0, %xmm0           /* d1 */

        /* d2 = |p[j+2] - p[j-2]| */
        vmovsd    144(%rax), %xmm1              /* p[j+2] */
        vsubsd    -80(%rax), %xmm1, %xmm1       /* p[j+2] - p[j-2] */
        vandpd    %xmm8, %xmm1, %xmm1           /* d2 */

        /* beta = d1 / max(d2, 1e-99) */
        vmaxsd    %xmm13, %xmm1, %xmm1
        vdivsd    %xmm1, %xmm0, %xmm2           /* beta */

        /* z = d1 / (gamma[j] * p[j]) */
        vmovsd    40(%rax), %xmm3               /* gamma[j] */
        vmulsd    32(%rax), %xmm3, %xmm3        /* gamma[j]*p[j] */
        vdivsd    %xmm3, %xmm0, %xmm3           /* z */

        /* f = max(0, min(1, (0.85 - beta)/(0.85 - 0.75))) */
        vsubsd    %xmm2, %xmm10, %xmm2          /* 0.85 - beta */
        vdivsd    %xmm11, %xmm2, %xmm2
        vminsd    %xmm9, %xmm2, %xmm2           /* min(1, .) */
        vmaxsd    %xmm14, %xmm2, %xmm2          /* max(0, .)  -> f */

        /* cand = max(f, min(1, (0.75 - z)/(0.75 - 0.25))) */
        vsubsd    %xmm3, %xmm12, %xmm3          /* 0.75 - z */
        vdivsd    %xmm15, %xmm3, %xmm3          /* / 0.5 */
        vminsd    %xmm9, %xmm3, %xmm3           /* min(1, .) */
        vmaxsd    %xmm3, %xmm2, %xmm3           /* max(f, .) */

        /* f(j) = (u[j+1] < u[j-1]) ? cand : 1.0 */
        vmovsd    64(%rax), %xmm4               /* u[j+1] */
        vcmpltsd  -48(%rax), %xmm4, %xmm4       /* mask: u[j+1] < u[j-1] */
        vblendvpd %xmm4, %xmm3, %xmm9, %xmm\k
        .endm

spark_flattening:
        testq   %rdi, %rdi
        jle     .Ldone                          /* defensive: nothing to do */

        /* ---- load the constant pool ---- */
        vmovapd .LCabs(%rip),  %xmm8            /* sign-clearing mask      */
        vmovsd  .LCone(%rip),  %xmm9            /* 1.0                     */
        vmovsd  .LCp85(%rip),  %xmm10           /* 0.85                    */
        vmovsd  .LCp75(%rip),  %xmm12           /* 0.75                    */
        vsubsd  %xmm12, %xmm10, %xmm11          /* 0.85 - 0.75 (exact fp)  */
        vmovsd  .LCtiny(%rip), %xmm13           /* 1e-99                   */
        vxorpd  %xmm14, %xmm14, %xmm14          /* 0.0                     */
        vmovsd  .LChalf(%rip), %xmm15           /* 0.5 = 0.75 - 0.25       */

        /* ---- prime the rolling window with f(-1) and f(0) ---- */
        leaq    112(%rsi), %rax                 /* cell -1: q + 56*(-1+3)  */
        COMPF   5                               /* %xmm5 = f(-1)           */
        addq    $56, %rax                       /* cell 0                  */
        COMPF   6                               /* %xmm6 = f(0)            */

        xorl    %ecx, %ecx                      /* i = 0                   */

        .p2align 4
.Lloop:
        addq    $56, %rax                       /* cell i+1                */
        COMPF   7                               /* %xmm7 = f(i+1)          */

        vminsd  %xmm6, %xmm5, %xmm0             /* min(f(i-1), f(i))       */
        vminsd  %xmm7, %xmm0, %xmm0             /* .. min f(i+1)           */
        vmovsd  %xmm0, (%rdx,%rcx,8)            /* flat[i]                 */

        vmovapd %xmm6, %xmm5                    /* shift the window        */
        vmovapd %xmm7, %xmm6

        addq    $1, %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop

.Ldone:
        ret
        .size   spark_flattening, .-spark_flattening

        .section .rodata
        .p2align 4
.LCabs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.LCone:
        .double 1.0
.LCp85:
        .double 0.85
.LCp75:
        .double 0.75
.LChalf:
        .double 0.5
.LCtiny:
        .double 1e-99

        .section .note.GNU-stack,"",@progbits
