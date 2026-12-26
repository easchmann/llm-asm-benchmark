    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

/* void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 * q layout: 7 doubles per cell, cells -1 .. n, so cell j is at
 * byte offset 56*(j+1).  For output index i we need cells i-1, i, i+1
 * at byte offsets 56*i, 56*i+56, 56*i+112.
 * Within a cell: 0=rho 8=u 16=v 24=w 32=p 40=gamma 48=eint
 */
spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone

    vmovapd %xmm0, %xmm15                /* xmm15 = tiny */
    vmovsd  .Lhalf(%rip), %xmm12         /* 0.5  */
    vmovsd  .Lmten(%rip), %xmm13         /* -0.1 */
    vmovapd .Labsm(%rip), %xmm14         /* abs mask */

    xorq    %rcx, %rcx                   /* i = 0 */
    xorq    %rax, %rax                   /* byte offset 56*i */

.Lloop:
    vmovsd  0(%rsi,%rax), %xmm0          /* rho_m */
    vmovsd  56(%rsi,%rax), %xmm1         /* rho_c */
    vmovsd  112(%rsi,%rax), %xmm2        /* rho_p */
    vmovsd  32(%rsi,%rax), %xmm3         /* p_m   */
    vmovsd  88(%rsi,%rax), %xmm4         /* p_c   */
    vmovsd  144(%rsi,%rax), %xmm5        /* p_p   */

    /* ---- condition 1: 0.5*|p_p - p_m| >= 0.5*min(p_m,p_c,p_p) ---- */
    vsubsd  %xmm3, %xmm5, %xmm6          /* p_p - p_m */
    vandpd  %xmm14, %xmm6, %xmm6         /* |dp| */
    vmulsd  %xmm12, %xmm6, %xmm6         /* 0.5*|dp| */

    vminsd  %xmm4, %xmm3, %xmm7
    vminsd  %xmm5, %xmm7, %xmm7          /* pmin */
    vmulsd  %xmm12, %xmm7, %xmm7         /* 0.5*pmin */

    /* ---- condition 2: 0.5*(u_p-u_m) <= -0.1*min(c_m,c_c,c_p) ---- */
    vmaxsd  %xmm15, %xmm0, %xmm0         /* rho < tiny -> tiny */
    vmaxsd  %xmm15, %xmm1, %xmm1
    vmaxsd  %xmm15, %xmm2, %xmm2

    vmulsd  40(%rsi,%rax), %xmm3, %xmm3  /* gamma_m * p_m */
    vmulsd  96(%rsi,%rax), %xmm4, %xmm4  /* gamma_c * p_c */
    vmulsd  152(%rsi,%rax), %xmm5, %xmm5 /* gamma_p * p_p */

    vdivsd  %xmm0, %xmm3, %xmm3
    vdivsd  %xmm1, %xmm4, %xmm4
    vdivsd  %xmm2, %xmm5, %xmm5

    vsqrtsd %xmm3, %xmm3, %xmm3          /* c_m */
    vsqrtsd %xmm4, %xmm4, %xmm4          /* c_c */
    vsqrtsd %xmm5, %xmm5, %xmm5          /* c_p */

    vminsd  %xmm4, %xmm3, %xmm8
    vminsd  %xmm5, %xmm8, %xmm8          /* cmin */
    vmulsd  %xmm13, %xmm8, %xmm8         /* -0.1*cmin */

    vmovsd  120(%rsi,%rax), %xmm9        /* u_p */
    vsubsd  8(%rsi,%rax), %xmm9, %xmm9   /* u_p - u_m */
    vmulsd  %xmm12, %xmm9, %xmm9         /* 0.5*du */

    xorl    %r8d, %r8d
    vcomisd %xmm7, %xmm6                 /* 0.5|dp|  vs 0.5*pmin   */
    jb      .Lstore                      /* <  or unordered -> 0   */
    vcomisd %xmm9, %xmm8                 /* -0.1*cmin vs 0.5*du    */
    jb      .Lstore                      /* <  or unordered -> 0   */
    movl    $1, %r8d

.Lstore:
    movq    %r8, (%rdx,%rcx,8)

    addq    $56, %rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop

.Ldone:
    ret

    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 16
.Labsm:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
.Lhalf:
    .double 0.5
.Lmten:
    .double -0.1

    .section .note.GNU-stack,"",@progbits
