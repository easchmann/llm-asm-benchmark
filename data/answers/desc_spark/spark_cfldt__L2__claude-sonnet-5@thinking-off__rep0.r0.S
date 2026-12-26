.globl spark_cfldt
.type spark_cfldt,@function

spark_cfldt:
    /* rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl */
    xorps   %xmm2, %xmm2          /* xmm2 = Rstar = 0 */
    movsd   %xmm0, %xmm3          /* save dx */
    movsd   %xmm1, %xmm4          /* save cfl */

    movsd   .Lone(%rip), %xmm5
    divsd   %xmm3, %xmm5          /* xmm5 = lambda = 1/dx */

    xorq    %rcx, %rcx            /* loop index */

.Lloop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    movq    %rcx, %rax
    imulq   $7, %rax
    leaq    (%rsi,%rax,8), %rax   /* pointer to q[7*i] */

    movsd   (%rax), %xmm6         /* rho */
    movsd   8(%rax), %xmm7        /* u */
    movsd   32(%rax), %xmm8       /* p */
    movsd   40(%rax), %xmm9       /* gamma */

    mulsd   %xmm8, %xmm9          /* gamma*p */
    divsd   %xmm6, %xmm9          /* a2 = gamma*p/rho */
    sqrtsd  %xmm9, %xmm9          /* a = sqrt(a2) */

    /* |u| */
    movsd   .Labsmask(%rip), %xmm10
    andpd   %xmm10, %xmm7

    addsd   %xmm9, %xmm7          /* s = |u| + a */
    mulsd   %xmm5, %xmm7          /* R_i = s * lambda */

    maxsd   %xmm7, %xmm2          /* Rstar = max(Rstar, R_i) */

    incq    %rcx
    jmp     .Lloop

.Ldone:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm2
    jne     .Lnonzero
    /* Rstar == 0 -> DBL_MAX */
    movsd   .LdblMax(%rip), %xmm0
    ret

.Lnonzero:
    movsd   %xmm4, %xmm0
    divsd   %xmm2, %xmm0
    ret

.section .rodata
.align 8
.Lone:
    .quad 0x3ff0000000000000   /* 1.0 */
.Labsmask:
    .quad 0x7fffffffffffffff
.LdblMax:
    .quad 0x7fefffffffffffff   /* DBL_MAX */
