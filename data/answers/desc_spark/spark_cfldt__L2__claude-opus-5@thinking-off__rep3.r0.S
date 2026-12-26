/* call-id: 950634 */
/* double spark_cfldt(long n, const double *q, double dx, double cfl) */

    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function

spark_cfldt:
    /* %rdi = n, %rsi = q, %xmm0 = dx, %xmm1 = cfl */

    /* %xmm2 = running max of s_i = |u| + sqrt(gamma*p/rho), start at 0 */
    xorpd   %xmm2, %xmm2

    testq   %rdi, %rdi
    jle     .Lzero                  /* n >= 1 per spec, but be safe */

    movq    %rdi, %rcx              /* loop counter */
    movq    %rsi, %rax              /* cursor into q */

.Lloop:
    movsd   0(%rax), %xmm3          /* rho    */
    movsd   8(%rax), %xmm4          /* u      */
    movsd   32(%rax), %xmm5         /* p      */
    movsd   40(%rax), %xmm6         /* gamma  */

    mulsd   %xmm6, %xmm5            /* gamma*p */
    divsd   %xmm3, %xmm5            /* a^2 = gamma*p/rho */
    sqrtsd  %xmm5, %xmm5            /* a */

    /* |u| : clear the sign bit */
    andpd   .LCabsmask(%rip), %xmm4

    addsd   %xmm5, %xmm4            /* s_i = |u| + a */

    maxsd   %xmm4, %xmm2            /* R* <- max(R*, s_i) */

    addq    $56, %rax               /* 7 doubles per cell */
    decq    %rcx
    jnz     .Lloop

    /* R* = maxs / dx  ; result = cfl / R* = cfl * dx / maxs */
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    jp      .Lzero                  /* NaN -> treat as degenerate */
    je      .Lzero                  /* max == 0 -> DBL_MAX */

    mulsd   %xmm0, %xmm1            /* cfl*dx */
    divsd   %xmm2, %xmm1            /* (cfl*dx)/maxs */
    movapd  %xmm1, %xmm0
    ret

.Lzero:
    movsd   .LCdblmax(%rip), %xmm0
    ret

    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .align  16
.LCabsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.LCdblmax:
    .quad   0x7fefffffffffffff      /* DBL_MAX */

    .section .note.GNU-stack,"",@progbits
