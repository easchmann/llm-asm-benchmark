/*
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * SysV AMD64 ABI:
 *   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl, return value in xmm0.
 *
 * Cell layout (7 doubles per cell, byte offsets within a 56-byte cell):
 *   0 density (rho), 8 x-velocity (u), 16 y-velocity, 24 z-velocity,
 *   32 pressure (p), 40 gamma, 48 internal energy (unused).
 */

    .section .rodata
    .p2align 3
.Lone:
    .quad 0x3FF0000000000000          /* 1.0 */
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF          /* clears sign bit */
.Ldblmax:
    .quad 0x7FEFFFFFFFFFFFFF          /* DBL_MAX */

    .text
    .globl spark_cfldt
    .type  spark_cfldt, @function

spark_cfldt:
    /* xmm2 = inv = 1.0 / dx (computed once; identical for every cell) */
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2

    /* xmm3 = maxrate = 0.0 */
    xorpd   %xmm3, %xmm3

    /* xmm4 = absolute-value mask */
    movsd   .Labsmask(%rip), %xmm4

    /* if n <= 0, skip the loop */
    test    %rdi, %rdi
    jle     .Lfinish

    mov     %rdi, %rcx                /* rcx = remaining cells */
    mov     %rsi, %rax                /* rax = pointer to current cell */

.Lloop:
    movsd   8(%rax), %xmm5            /* u */
    andpd   %xmm4, %xmm5              /* xmm5 = |u| */

    movsd   40(%rax), %xmm6           /* gamma */
    mulsd   32(%rax), %xmm6           /* gamma * p */
    divsd   (%rax), %xmm6             /* gamma * p / rho */
    sqrtsd  %xmm6, %xmm6              /* sound speed c */

    addsd   %xmm6, %xmm5              /* |u| + c */
    mulsd   %xmm2, %xmm5              /* rate = (|u| + c) * (1/dx) */

    /* xmm5 = (rate > maxrate) ? rate : maxrate
       (NaN rate leaves maxrate unchanged, matching the C comparison) */
    maxsd   %xmm3, %xmm5
    movapd  %xmm5, %xmm3              /* maxrate = xmm5 */

    add     $56, %rax
    dec     %rcx
    jnz     .Lloop

.Lfinish:
    /* if maxrate == 0, return DBL_MAX */
    xorpd   %xmm7, %xmm7
    ucomisd %xmm7, %xmm3
    je      .Lreturn_max

    /* return cfl / maxrate */
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    ret

.Lreturn_max:
    movsd   .Ldblmax(%rip), %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .note.GNU-stack,"",@progbits
