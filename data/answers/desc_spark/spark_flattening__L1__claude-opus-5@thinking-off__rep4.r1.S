/* spark_flattening: SPARK-style flattening coefficient
 *
 * void spark_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * q layout: 7 doubles per cell, cells -3 .. n+2.
 *   value v of cell i  ->  q[7*(i+3)+v]  ->  byte offset 56*(i+3) + 8*v
 *   v = 0 density, 1 vx, 2 vy, 3 vz, 4 pressure, 5 gamma, 6 eint
 *
 * flat[i] = min over j in {i-1, i, i+1} of f(j), capped at 1.
 */

    .text
    .globl  spark_flattening
    .type   spark_flattening, @function

/* ---------------------------------------------------------------------------
 * FEVAL j, out
 *   out  <- f(j)        (xmm register, scalar double in lane 0)
 *   j    <- 64-bit GPR holding the cell index (not modified)
 *   clobbers: %rax, %r10, %xmm0 - %xmm5
 *   reads constants from %xmm8 - %xmm15, cell-0 base from %rcx
 * ------------------------------------------------------------------------- */
.macro FEVAL jreg, out
    /* %rax = 56*j = 8*(7*j) = 8*(8*j - j) */
    movq    \jreg, %rax
    shlq    $3, %rax                        /* 8*j                        */
    subq    \jreg, %rax                     /* 7*j                        */
    shlq    $3, %rax                        /* 56*j                       */
    addq    %rcx, %rax                      /* &q[7*(j+3)] : cell j base  */

    /* d1 = |p[j+1] - p[j-1]|   (pressure = field 4 = +32) */
    vmovsd  88(%rax), %xmm0                 /* p[j+1] : 32 + 56           */
    vsubsd  -24(%rax), %xmm0, %xmm0         /* p[j-1] : 32 - 56           */
    vandpd  %xmm9, %xmm0, %xmm0             /* d1                         */

    /* d2 = |p[j+2] - p[j-2]| */
    vmovsd  144(%rax), %xmm1                /* p[j+2] : 32 + 112          */
    vsubsd  -80(%rax), %xmm1, %xmm1         /* p[j-2] : 32 - 112          */
    vandpd  %xmm9, %xmm1, %xmm1             /* d2                         */

    /* beta = d1 / max(d2, 1e-99) */
    vmaxsd  %xmm11, %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm2             /* beta                       */

    /* z = d1 / (gamma[j] * p[j]) */
    vmovsd  40(%rax), %xmm3                 /* gamma[j] : field 5         */
    vmulsd  32(%rax), %xmm3, %xmm3          /* * p[j]   : field 4         */
    vdivsd  %xmm3, %xmm0, %xmm3             /* z                          */

    /* f = max(0, min(1, (0.85 - beta) / (0.85 - 0.75))) */
    vsubsd  %xmm2, %xmm12, %xmm4
    vmulsd  %xmm13, %xmm4, %xmm4            /* * 10.0                     */
    vminsd  %xmm10, %xmm4, %xmm4            /* min with 1.0               */
    vmaxsd  %xmm8,  %xmm4, %xmm4            /* max with 0.0  -> f         */

    /* cand = max(f, min(1, (0.75 - z) / (0.75 - 0.25))) */
    vsubsd  %xmm3, %xmm14, %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1            /* * 2.0                      */
    vminsd  %xmm10, %xmm1, %xmm1            /* min with 1.0               */
    vmaxsd  %xmm4,  %xmm1, %xmm1            /* max with f    -> cand      */

    /* out = (u[j+1] < u[j-1]) ? cand : 1.0     (x-velocity = field 1 = +8) */
    vmovsd  64(%rax), %xmm2                 /* u[j+1] : 8 + 56            */
    vmovsd  -48(%rax), %xmm3                /* u[j-1] : 8 - 56            */
    vcmpltsd %xmm3, %xmm2, %xmm5            /* mask = u[j+1] < u[j-1]     */
    vblendvpd %xmm5, %xmm1, %xmm10, \out
.endm

spark_flattening:
    .cfi_startproc
    testq   %rdi, %rdi
    jle     .Ldone

    /* %rcx = base of cell 0 = q + 56*3 */
    leaq    168(%rsi), %rcx

    /* constants */
    vmovsd  .Lc_absmask(%rip), %xmm9        /* 0x7fff...ffff (abs mask)   */
    vmovsd  .Lc_one(%rip),     %xmm10       /* 1.0                        */
    vmovsd  .Lc_tiny(%rip),    %xmm11       /* 1e-99                      */
    vmovsd  .Lc_p85(%rip),     %xmm12       /* 0.85                       */
    vmovsd  .Lc_ten(%rip),     %xmm13       /* 1/(0.85-0.75) = 10.0       */
    vmovsd  .Lc_p75(%rip),     %xmm14       /* 0.75                       */
    vmovsd  .Lc_two(%rip),     %xmm15       /* 1/(0.75-0.25) = 2.0        */
    vxorpd  %xmm8, %xmm8, %xmm8             /* 0.0                        */

    /* prime the rolling window: %xmm6 = f(-1), %xmm7 = f(0) */
    movq    $-1, %r8
    FEVAL   %r8, %xmm6
    xorq    %r8, %r8
    FEVAL   %r8, %xmm7

    xorq    %r9, %r9                        /* i = 0                      */

    .p2align 4
.Lloop:
    leaq    1(%r9), %r8
    FEVAL   %r8, %xmm2                      /* f(i+1)  (xmm2 is scratch)  */

    vminsd  %xmm7, %xmm6, %xmm0             /* min(f(i-1), f(i))          */
    vminsd  %xmm2, %xmm0, %xmm0             /* min with f(i+1)            */
    vmovsd  %xmm0, (%rdx,%r9,8)             /* flat[i]                    */

    vmovapd %xmm7, %xmm6                    /* shift window               */
    vmovapd %xmm2, %xmm7

    addq    $1, %r9
    cmpq    %rdi, %r9
    jl      .Lloop

.Ldone:
    ret
    .cfi_endproc
    .size   spark_flattening, .-spark_flattening

    .section .rodata
    .p2align 4
.Lc_absmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.Lc_one:
    .double 1.0
.Lc_tiny:
    .double 1e-99
.Lc_p85:
    .double 0.85
.Lc_ten:
    .double 10.0
.Lc_p75:
    .double 0.75
.Lc_two:
    .double 2.0

    .section .note.GNU-stack,"",@progbits
