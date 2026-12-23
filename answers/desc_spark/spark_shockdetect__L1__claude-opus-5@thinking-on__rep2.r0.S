/* spark_shockdetect: shock detection for the x-sweep
 *
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 * q layout: 7 doubles per cell, cells -1 .. n  ->  cell j at q + 56*(j+1)
 *   [0]=rho [1]=u [2]=v [3]=w [4]=p [5]=gamma [6]=eint
 *
 * call-id: 518136
 */

    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function
    .p2align 4
spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone

    /* load constants */
    vmovsd  .LC_half(%rip),     %xmm15      /* 0.5   */
    vmovsd  .LC_negtenth(%rip), %xmm14      /* -0.1  */
    vmovsd  .LC_absmask(%rip),  %xmm13      /* |x| mask */

    movq    %rsi, %rax                      /* %rax -> cell (i-1), i = 0 */

    /* ---- cell -1 : p_m (xmm1), c_m (xmm2) ---- */
    vmovsd  32(%rax), %xmm1                 /* p     */
    vmovsd  40(%rax), %xmm9                 /* gamma */
    vmovsd    (%rax), %xmm10                /* rho   */
    vmaxsd  %xmm0,  %xmm10, %xmm10          /* max(rho,tiny) */
    vmulsd  %xmm1,  %xmm9,  %xmm9           /* gamma*p */
    vdivsd  %xmm10, %xmm9,  %xmm9
    vsqrtsd %xmm9,  %xmm9,  %xmm2           /* c_m */

    /* ---- cell 0 : p_c (xmm4), c_c (xmm5) ---- */
    vmovsd  88(%rax),  %xmm4                /* p     (56+32) */
    vmovsd  96(%rax),  %xmm9                /* gamma (56+40) */
    vmovsd  56(%rax),  %xmm10               /* rho   (56+ 0) */
    vmaxsd  %xmm0,  %xmm10, %xmm10
    vmulsd  %xmm4,  %xmm9,  %xmm9
    vdivsd  %xmm10, %xmm9,  %xmm9
    vsqrtsd %xmm9,  %xmm9,  %xmm5           /* c_c */

    .p2align 4
.Lloop:
    /* ---- cell i+1 (at %rax+112) : p_p (xmm6), c_p (xmm7) ---- */
    vmovsd  144(%rax), %xmm6                /* p     (112+32) */
    vmovsd  152(%rax), %xmm9                /* gamma (112+40) */
    vmovsd  112(%rax), %xmm10               /* rho   (112+ 0) */
    vmaxsd  %xmm0,  %xmm10, %xmm10          /* max(rho,tiny) */
    vmulsd  %xmm6,  %xmm9,  %xmm9           /* gamma*p */
    vdivsd  %xmm10, %xmm9,  %xmm9
    vsqrtsd %xmm9,  %xmm9,  %xmm7           /* c_p */

    /* velocities of the two neighbours */
    vmovsd    8(%rax), %xmm3                /* u[i-1] */
    vmovsd  120(%rax), %xmm8                /* u[i+1] (112+8) */

    /* 0.5 * pmin */
    vminsd  %xmm4,  %xmm1,  %xmm9
    vminsd  %xmm6,  %xmm9,  %xmm9
    vmulsd  %xmm15, %xmm9,  %xmm9

    /* -(0.1 * cmin)  ==  (-0.1) * cmin   (cmin >= 0) */
    vminsd  %xmm5,  %xmm2,  %xmm10
    vminsd  %xmm7,  %xmm10, %xmm10
    vmulsd  %xmm14, %xmm10, %xmm10

    /* grad = |0.5 * (p[i+1] - p[i-1])| */
    vsubsd  %xmm1,  %xmm6,  %xmm11
    vmulsd  %xmm15, %xmm11, %xmm11
    vandpd  %xmm13, %xmm11, %xmm11

    /* div = 0.5 * (u[i+1] - u[i-1]) */
    vsubsd  %xmm3,  %xmm8,  %xmm12
    vmulsd  %xmm15, %xmm12, %xmm12

    /* shock[i] = (grad >= 0.5*pmin) && (-(0.1*cmin) >= div) */
    xorl    %r8d, %r8d
    vcomisd %xmm9,  %xmm11                  /* grad vs 0.5*pmin */
    setae   %r8b
    xorl    %r9d, %r9d
    vcomisd %xmm12, %xmm10                  /* -(0.1*cmin) vs div */
    setae   %r9b
    andl    %r9d, %r8d
    movq    %r8, (%rdx)

    /* shift the rolling window one cell to the right */
    vmovapd %xmm4, %xmm1                    /* p_m <- p_c */
    vmovapd %xmm5, %xmm2                    /* c_m <- c_c */
    vmovapd %xmm6, %xmm4                    /* p_c <- p_p */
    vmovapd %xmm7, %xmm5                    /* c_c <- c_p */

    addq    $56, %rax
    addq    $8,  %rdx
    decq    %rdi
    jnz     .Lloop

.Ldone:
    ret
    .size   spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .p2align 4
.LC_half:
    .double 0.5
.LC_negtenth:
    .double -0.1
.LC_absmask:
    .quad   0x7FFFFFFFFFFFFFFF
    .quad   0x7FFFFFFFFFFFFFFF

    .section .note.GNU-stack,"",@progbits
