    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

/* double spark_cfldt(long n, const double *q, double dx, double cfl)
 *   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
 *
 * a2  = gamma*p/rho
 * s   = |u| + sqrt(a2)
 * R*  = max(0, max_i s_i) / dx
 * ret = (R* != 0) ? cfl / R* : DBL_MAX
 */
spark_cfldt:
    .cfi_startproc

    vxorpd      %xmm2, %xmm2, %xmm2        /* xmm2 = smax = 0.0 */
    testq       %rdi, %rdi
    jle         .Ldone                     /* n >= 1 per contract, but be safe */

    vmovsd      .LC_absmask(%rip), %xmm5   /* mask to clear sign bit */

.Lloop:
    vmovsd      0(%rsi), %xmm3             /* rho   */
    vmovsd      32(%rsi), %xmm4            /* p     */
    vmulsd      40(%rsi), %xmm4, %xmm4     /* gamma*p */
    vdivsd      %xmm3, %xmm4, %xmm4        /* a2 = gamma*p/rho */
    vsqrtsd     %xmm4, %xmm4, %xmm4        /* a = sqrt(a2) */

    vmovsd      8(%rsi), %xmm3             /* u */
    vandpd      %xmm5, %xmm3, %xmm3        /* |u| */
    vaddsd      %xmm4, %xmm3, %xmm3        /* s = |u| + a */

    vmaxsd      %xmm2, %xmm3, %xmm2        /* smax = max(smax, s) */

    addq        $56, %rsi                  /* 7 doubles per cell */
    decq        %rdi
    jne         .Lloop

.Ldone:
    /* R* = smax / dx */
    vdivsd      %xmm0, %xmm2, %xmm2
    vxorpd      %xmm3, %xmm3, %xmm3
    vucomisd    %xmm3, %xmm2               /* compare R* with 0.0 */
    je          .Lzero                     /* R* == 0  -> DBL_MAX */

    vdivsd      %xmm2, %xmm1, %xmm0        /* cfl / R* */
    ret

.Lzero:
    vmovsd      .LC_dblmax(%rip), %xmm0
    ret

    .cfi_endproc
    .size spark_cfldt, .-spark_cfldt

    .section    .rodata.cst8,"aM",@progbits,8
    .align      8
.LC_absmask:
    .quad       0x7fffffffffffffff
.LC_dblmax:
    .quad       0x7fefffffffffffff         /* DBL_MAX */
