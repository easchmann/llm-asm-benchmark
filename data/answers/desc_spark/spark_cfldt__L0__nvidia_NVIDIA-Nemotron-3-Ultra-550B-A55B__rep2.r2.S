/* spark_cfldt.S */
/* double spark_cfldt(long n, const double *q, double dx, double cfl) */

.text
.p2align 4
.globl  spark_cfldt
.type   spark_cfldt, @function

spark_cfldt:
    /* rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl */
    mov     %rdi, %rcx                /* loop counter */
    test    %rcx, %rcx
    jz      .Lloop_end                /* if n == 0, skip loop (n>=1 per spec, but safe) */

    /* load constant 1.0 into xmm2 */
    movabs  $0x3FF0000000000000, %rax
    vmovq   %rax, %xmm2
    /* xmm2 = 1.0 / dx */
    vdivsd  %xmm0, %xmm2, %xmm2       /* xmm2 = 1.0 / dx (inv) */

    /* maxrate = 0.0 */
    vxorpd  %xmm3, %xmm3, %xmm3

    /* absolute value mask (clear sign bit) */
    movabs  $0x7FFFFFFFFFFFFFFF, %rax
    vmovq   %rax, %xmm8

.Lloop:
    /* load VELX (offset 8) */
    vmovsd  8(%rsi), %xmm4
    /* u = |VELX| */
    vandpd  %xmm8, %xmm4, %xmm4

    /* load GAMC (offset 40), PRES (offset 32), DENS (offset 0) */
    vmovsd  40(%rsi), %xmm5
    vmovsd  32(%rsi), %xmm6
    vmovsd  (%rsi), %xmm7

    /* rate = (u + sqrt(GAMC * PRES / DENS)) * inv */
    vmulsd  %xmm6, %xmm5, %xmm5       /* GAMC * PRES */
    vdivsd  %xmm7, %xmm5, %xmm5       /* (GAMC * PRES) / DENS */
    sqrtsd  %xmm5, %xmm5              /* sqrt (SSE2, two operands) */
    vaddsd  %xmm4, %xmm5, %xmm5       /* + u */
    vmulsd  %xmm2, %xmm5, %xmm5       /* * inv */

    /* maxrate = max(maxrate, rate) */
    vmaxsd  %xmm5, %xmm3, %xmm3

    add     $56, %rsi                 /* advance to next cell (7 * 8) */
    dec     %rcx
    jnz     .Lloop

.Lloop_end:
    /* if maxrate == 0.0 return DBL_MAX else return cfl / maxrate */
    vxorpd  %xmm0, %xmm0, %xmm0       /* zero */
    vucomisd %xmm3, %xmm0
    je      .Lmaxrate_zero

    /* return cfl / maxrate */
    vdivsd  %xmm3, %xmm1, %xmm0
    ret

.Lmaxrate_zero:
    /* DBL_MAX = 0x7FEFFFFFFFFFFFFF */
    movabs  $0x7FEFFFFFFFFFFFFF, %rax
    vmovq   %rax, %xmm0
    ret

.size   spark_cfldt, .-spark_cfldt
