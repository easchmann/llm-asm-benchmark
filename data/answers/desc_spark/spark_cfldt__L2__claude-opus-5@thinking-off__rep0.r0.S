    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function

/* double spark_cfldt(long n, const double *q, double dx, double cfl)
 *   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
 */
spark_cfldt:
    .cfi_startproc
    /* smax = 0 */
    xorpd       %xmm2, %xmm2            /* xmm2 = running max of s_i */
    testq       %rdi, %rdi
    jle         .Ldone

.Lloop:
    movsd       32(%rsi), %xmm3         /* p */
    mulsd       40(%rsi), %xmm3         /* gamma * p */
    divsd       0(%rsi), %xmm3          /* a^2 = gamma*p/rho */
    sqrtsd      %xmm3, %xmm3            /* a */
    movsd       8(%rsi), %xmm4          /* u */
    andpd       .Labsmask(%rip), %xmm4  /* |u| */
    addsd       %xmm4, %xmm3            /* s_i = |u| + a */
    maxsd       %xmm3, %xmm2            /* smax = max(smax, s_i) */
    addq        $56, %rsi               /* 7 doubles per cell */
    decq        %rdi
    jne         .Lloop

.Ldone:
    /* R* = smax / dx  (smax >= 0, dx > 0) */
    divsd       %xmm0, %xmm2            /* Rstar */
    xorpd       %xmm3, %xmm3
    ucomisd     %xmm3, %xmm2
    jbe         .Lzero                  /* Rstar <= 0 (i.e. == 0) -> DBL_MAX */

    divsd       %xmm2, %xmm1            /* cfl / Rstar */
    movapd      %xmm1, %xmm0
    ret

.Lzero:
    movsd       .Ldblmax(%rip), %xmm0
    ret
    .cfi_endproc
    .size   spark_cfldt, .-spark_cfldt

    .section    .rodata.cst16,"aM",@progbits,16
    .align  16
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .align  8
.Ldblmax:
    .quad   0x7fefffffffffffff      /* DBL_MAX */

    .section    .note.GNU-stack,"",@progbits
