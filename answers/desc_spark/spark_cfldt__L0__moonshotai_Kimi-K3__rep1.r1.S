    .text
    .p2align 4
    .globl spark_cfldt
    .type spark_cfldt, @function

/* double spark_cfldt(long n, const double *q, double dx, double cfl)
   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl */
spark_cfldt:
    /* xmm7 = bitmask 0x7fff... (fabs via clearing the sign bit) */
    movabs  $0x7fffffffffffffff, %rax
    vmovq   %rax, %xmm7

    /* xmm4 = inv = 1.0 / dx */
    movabs  $0x3ff0000000000000, %rax
    vmovq   %rax, %xmm4
    vdivsd  %xmm0, %xmm4, %xmm4

    vxorpd  %xmm5, %xmm5, %xmm5       /* xmm5 = maxrate = 0.0 */
    vxorpd  %xmm6, %xmm6, %xmm6       /* xmm6 = maxrate * cfl (= 0.0) */

    /* rax = end pointer = q + 56*n  (7 doubles per cell) */
    imul    $56, %rdi, %rax
    add     %rsi, %rax

    .p2align 4
.Lloop:
    /* u = fabs(c[VELX]) */
    vmovsd  8(%rsi), %xmm2            /* c[VELX] */
    vandpd  %xmm7, %xmm2, %xmm2       /* u */

    /* cs = sqrt(c[GAMC] * c[PRES] / c[DENS]) */
    vmovsd  40(%rsi), %xmm3           /* c[GAMC] */
    vmulsd  32(%rsi), %xmm3, %xmm3    /* gamma * pressure */
    vdivsd  (%rsi), %xmm3, %xmm3      /* / density */
    vsqrtsd %xmm3, %xmm3, %xmm3       /* sound speed */

    /* rate = (u + cs) * inv ; rc = rate * cfl */
    vaddsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm4, %xmm2, %xmm2       /* xmm2 = rate */
    vmulsd  %xmm1, %xmm2, %xmm3       /* xmm3 = rate * cfl */

    /* update max when rate*cfl > maxrate*cfl */
    /* ucomisd treats unordered as "<=", matching C '>' with NaN */
    vucomisd %xmm6, %xmm3
    jbe     .Lskip
    vmovapd %xmm2, %xmm5              /* maxrate = rate */
    vmovapd %xmm3, %xmm6              /* m = rate * cfl */
.Lskip:
    add     $56, %rsi
    cmp     %rax, %rsi
    jb      .Lloop

    /* return maxrate != 0.0 ? cfl / maxrate : DBL_MAX */
    vxorpd  %xmm7, %xmm7, %xmm7
    vucomisd %xmm7, %xmm5
    je      .Ldmax
    vdivsd  %xmm5, %xmm1, %xmm0       /* cfl / maxrate */
    ret
.Ldmax:
    movabs  $0x7fefffffffffffff, %rax /* DBL_MAX */
    vmovq   %rax, %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt
    .section .note.GNU-stack,"",@progbits
