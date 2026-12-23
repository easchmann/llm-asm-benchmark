    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

spark_cfldt:
    /* rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl */
    /* compute invdx = 1/dx */
    movsd       %xmm0, %xmm3            /* dx */
    movsd       .LC_one(%rip), %xmm2
    divsd       %xmm3, %xmm2            /* xmm2 = 1/dx */
    xorpd       %xmm4, %xmm4            /* maxrate = 0 */
    movsd       .LC_absmask(%rip), %xmm5

.Lloop:
    movsd       0(%rsi), %xmm6          /* rho */
    movsd       8(%rsi), %xmm7          /* u */
    movsd       32(%rsi), %xmm0         /* p */
    movsd       40(%rsi), %xmm3         /* gamma */
    mulsd       %xmm3, %xmm0            /* gamma*p */
    divsd       %xmm6, %xmm0            /* gamma*p/rho */
    sqrtsd      %xmm0, %xmm0            /* sound speed */
    andpd       %xmm5, %xmm7            /* |u| */
    addsd       %xmm7, %xmm0            /* |u| + cs */
    mulsd       %xmm2, %xmm0            /* times 1/dx */
    maxsd       %xmm0, %xmm4            /* maxrate = max(maxrate, rate) */
    addq        $56, %rsi
    decq        %rdi
    jne         .Lloop

    /* if maxrate equals zero, return DBL_MAX */
    xorpd       %xmm0, %xmm0
    ucomisd     %xmm0, %xmm4
    jp          .Ldiv                   /* NaN: unordered, just divide */
    je          .Lzero

.Ldiv:
    divsd       %xmm4, %xmm1
    movapd      %xmm1, %xmm0
    ret

.Lzero:
    movsd       .LC_dblmax(%rip), %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section    .rodata
    .align 8
.LC_one:
    .quad       0x3ff0000000000000      /* 1.0 */
.LC_absmask:
    .quad       0x7fffffffffffffff
.LC_dblmax:
    .quad       0x7fefffffffffffff      /* DBL_MAX */
