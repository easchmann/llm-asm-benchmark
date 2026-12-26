/* spark_flattening: PPM flattening coefficient
 *
 * void spark_flattening(long n, const double *q, double *flat)
 *
 * q: 7 doubles per cell, cells -3 .. n+2, base pointer is cell -3.
 *    offsets within a cell: 0 rho, 1 u_x, 2 u_y, 3 u_z, 4 p, 5 gamma, 6 eint
 * flat: n doubles, flat[i] = min over j in {i-1,i,i+1} of val[j]
 *
 * val[j] = 1                                        if u[j+1] >= u[j-1]
 *        = max( clamp01((0.85-beta)*10),
 *               min((0.75-z)*2, 1) )                 otherwise
 * with d    = |p[j+1]-p[j-1]|
 *      beta = d / max(|p[j+2]-p[j-2]|, 1e-99)
 *      z    = d / (gamma[j]*p[j])
 */

        .text
        .globl  spark_flattening
        .type   spark_flattening, @function

/* register use:
 *   rdi = n
 *   rsi = q (cell -3)
 *   rdx = flat
 *   rcx = pointer to cell j (i.e. &q[7*(j+3)])
 *   r8  = loop counter for j
 *   xmm8  = val[j-2]  (oldest in window)
 *   xmm9  = val[j-1]
 *   xmm10 = val[j]    (newest)
 *   xmm11 = 1.0
 *   xmm12 = 0.0
 *   xmm13 = 0.85
 *   xmm14 = 10.0
 *   xmm15 = 0.75
 *   xmm7  = 2.0
 *   xmm6  = 1e-99
 *   xmm5  = abs mask
 */

spark_flattening:
        .cfi_startproc

        /* constants */
        vmovsd  .LC_one(%rip),   %xmm11
        vxorpd  %xmm12, %xmm12, %xmm12
        vmovsd  .LC_p85(%rip),   %xmm13
        vmovsd  .LC_ten(%rip),   %xmm14
        vmovsd  .LC_p75(%rip),   %xmm15
        vmovsd  .LC_two(%rip),   %xmm7
        vmovsd  .LC_tiny(%rip),  %xmm6
        vmovsd  .LC_absm(%rip),  %xmm5

        /* The j-loop runs j = -1 .. n  (that is n+2 iterations).
         * Cell j = -1 lives at q + 7*((-1)+3)*8 = q + 112.
         * After computing val[j] we have val[j-2],val[j-1],val[j] and can
         * emit flat[j-1] = min(val[j-2],val[j-1],val[j]) once j >= 1.
         * So: prime with j = -1 and j = 0, then loop j = 1 .. n emitting
         * flat[j-1] each time, which covers flat[0] .. flat[n-1].
         */

        leaq    112(%rsi), %rcx         /* &cell(-1) */

        /* ---- prime: j = -1 ---- */
        /* xmm9 <- val[-1] */
        movq    %rcx, %rax
        call_val_inline_1:
        /* inlined val computation, result in xmm0 */
        vmovsd  32(%rax), %xmm1         /* p[j]        (cell j, off 4) */
        vmovsd  88(%rax), %xmm2         /* p[j+1]      (cell j+1)      */
        vmovsd  -24(%rax), %xmm3        /* p[j-1]                      */
        vmovsd  144(%rax), %xmm4        /* p[j+2]                      */
        vmovsd  -80(%rax), %xmm8        /* p[j-2]                      */
        vmovsd  8(%rax), %xmm0          /* u[j]   (unused, keeps form) */

        vsubsd  %xmm3, %xmm2, %xmm2     /* p[j+1]-p[j-1] */
        vandpd  %xmm5, %xmm2, %xmm2     /* d */
        vsubsd  %xmm8, %xmm4, %xmm4     /* p[j+2]-p[j-2] */
        vandpd  %xmm5, %xmm4, %xmm4
        vmaxsd  %xmm6, %xmm4, %xmm4     /* max(|dp2|, 1e-99) */
        vdivsd  %xmm4, %xmm2, %xmm4     /* beta */
        vmulsd  40(%rax), %xmm1, %xmm1  /* gamma[j]*p[j] */
        vdivsd  %xmm1, %xmm2, %xmm2     /* z */

        vsubsd  %xmm4, %xmm13, %xmm4    /* 0.85 - beta */
        vmulsd  %xmm14, %xmm4, %xmm4    /* *10 */
        vmaxsd  %xmm12, %xmm4, %xmm4    /* max(.,0) */
        vminsd  %xmm11, %xmm4, %xmm4    /* min(.,1) -> clamp01 */

        vsubsd  %xmm2, %xmm15, %xmm2    /* 0.75 - z */
        vmulsd  %xmm7, %xmm2, %xmm2     /* *2 */
        vminsd  %xmm11, %xmm2, %xmm2    /* min(.,1) only */

        vmaxsd  %xmm2, %xmm4, %xmm0     /* candidate value */

        /* select 1.0 when u[j+1] >= u[j-1] */
        vmovsd  64(%rax), %xmm1         /* u[j+1] */
        vmovsd  -48(%rax), %xmm3        /* u[j-1] */
        vcmpltsd %xmm3, %xmm1, %xmm1    /* mask = (u[j+1] < u[j-1]) */
        vblendvpd %xmm1, %xmm0, %xmm11, %xmm0

        vmovapd %xmm0, %xmm9            /* val[-1] */

        /* ---- prime: j = 0 ---- */
        addq    $56, %rcx               /* &cell(0) */
        movq    %rcx, %rax

        vmovsd  32(%rax), %xmm1
        vmovsd  88(%rax), %xmm2
        vmovsd  -24(%rax), %xmm3
        vmovsd  144(%rax), %xmm4
        vmovsd  -80(%rax), %xmm8

        vsubsd  %xmm3, %xmm2, %xmm2
        vandpd  %xmm5, %xmm2, %xmm2
        vsubsd  %xmm8, %xmm4, %xmm4
        vandpd  %xmm5, %xmm4, %xmm4
        vmaxsd  %xmm6, %xmm4, %xmm4
        vdivsd  %xmm4, %xmm2, %xmm4
        vmulsd  40(%rax), %xmm1, %xmm1
        vdivsd  %xmm1, %xmm2, %xmm2

        vsubsd  %xmm4, %xmm13, %xmm4
        vmulsd  %xmm14, %xmm4, %xmm4
        vmaxsd  %xmm12, %xmm4, %xmm4
        vminsd  %xmm11, %xmm4, %xmm4

        vsubsd  %xmm2, %xmm15, %xmm2
        vmulsd  %xmm7, %xmm2, %xmm2
        vminsd  %xmm11, %xmm2, %xmm2

        vmaxsd  %xmm2, %xmm4, %xmm0

        vmovsd  64(%rax), %xmm1
        vmovsd  -48(%rax), %xmm3
        vcmpltsd %xmm3, %xmm1, %xmm1
        vblendvpd %xmm1, %xmm0, %xmm11, %xmm0

        vmovapd %xmm9, %xmm8            /* val[-1] -> oldest */
        vmovapd %xmm0, %xmm9            /* val[0]            */

        /* ---- main loop: j = 1 .. n, emit flat[j-1] ---- */
        movq    $1, %r8                 /* j */

.Lloop:
        addq    $56, %rcx               /* &cell(j) */
        movq    %rcx, %rax

        vmovsd  32(%rax), %xmm1         /* p[j]   */
        vmovsd  88(%rax), %xmm2         /* p[j+1] */
        vmovsd  -24(%rax), %xmm3        /* p[j-1] */
        vmovsd  144(%rax), %xmm4        /* p[j+2] */
        vmovsd  -80(%rax), %xmm10       /* p[j-2] */

        vsubsd  %xmm3, %xmm2, %xmm2     /* p[j+1]-p[j-1] */
        vandpd  %xmm5, %xmm2, %xmm2     /* d */
        vsubsd  %xmm10, %xmm4, %xmm4    /* p[j+2]-p[j-2] */
        vandpd  %xmm5, %xmm4, %xmm4
        vmaxsd  %xmm6, %xmm4, %xmm4
        vdivsd  %xmm4, %xmm2, %xmm4     /* beta */
        vmulsd  40(%rax), %xmm1, %xmm1  /* gamma[j]*p[j] */
        vdivsd  %xmm1, %xmm2, %xmm2     /* z */

        vsubsd  %xmm4, %xmm13, %xmm4
        vmulsd  %xmm14, %xmm4, %xmm4
        vmaxsd  %xmm12, %xmm4, %xmm4
        vminsd  %xmm11, %xmm4, %xmm4    /* clamp01((0.85-beta)*10) */

        vsubsd  %xmm2, %xmm15, %xmm2
        vmulsd  %xmm7, %xmm2, %xmm2
        vminsd  %xmm11, %xmm2, %xmm2    /* min((0.75-z)*2, 1)      */

        vmaxsd  %xmm2, %xmm4, %xmm0

        vmovsd  64(%rax), %xmm1         /* u[j+1] */
        vmovsd  -48(%rax), %xmm3        /* u[j-1] */
        vcmpltsd %xmm3, %xmm1, %xmm1
        vblendvpd %xmm1, %xmm0, %xmm11, %xmm10   /* val[j] */

        /* flat[j-1] = min(val[j-2], val[j-1], val[j]) */
        vminsd  %xmm9,  %xmm8,  %xmm0
        vminsd  %xmm10, %xmm0,  %xmm0
        vmovsd  %xmm0, -8(%rdx,%r8,8)

        /* shift window */
        vmovapd %xmm9,  %xmm8
        vmovapd %xmm10, %xmm9

        addq    $1, %r8
        cmpq    %rdi, %r8
        jle     .Lloop

        vzeroupper
        ret
        .cfi_endproc
        .size   spark_flattening, .-spark_flattening

        .section .rodata
        .align 8
.LC_one:        .double 1.0
.LC_two:        .double 2.0
.LC_ten:        .double 10.0
.LC_p85:        .double 0.85
.LC_p75:        .double 0.75
.LC_tiny:       .double 1e-99
.LC_absm:       .quad   0x7fffffffffffffff
