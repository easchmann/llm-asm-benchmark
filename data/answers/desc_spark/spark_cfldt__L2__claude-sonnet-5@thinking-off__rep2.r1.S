.text
.globl spark_cfldt
.type spark_cfldt,@function

spark_cfldt:
    /* rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl */
    movsd   %xmm1, %xmm4           /* save cfl */

    movsd   .Lone(%rip), %xmm6
    divsd   %xmm0, %xmm6           /* xmm6 = lambda = 1/dx */

    xorpd   %xmm2, %xmm2           /* Rstar = 0 */
    xorq    %rcx, %rcx             /* i = 0 */

.Lloop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    /* offset = rcx*7*8 = rcx*56 */
    movq    %rcx, %rax
    leaq    (%rax,%rax,2), %rax    /* rax = rcx*3 */
    leaq    (%rax,%rax,1), %rax    /* rax = rcx*6 */
    addq    %rcx, %rax             /* rax = rcx*7 */
    leaq    (%rsi,%rax,8), %rax    /* pointer to cell */

    movsd   (%rax), %xmm7          /* rho */
    movsd   8(%rax), %xmm8         /* u */
    movsd   32(%rax), %xmm9        /* p */
    movsd   40(%rax), %xmm10       /* gamma */

    mulsd   %xmm9, %xmm10          /* gamma*p */
    divsd   %xmm7, %xmm10          /* a2 = gamma*p/rho */
    sqrtsd  %xmm10, %xmm10         /* a = sqrt(a2) */

    andpd   .Labs_mask(%rip), %xmm8  /* |u| */

    addsd   %xmm10, %xmm8          /* s = |u| + a */
    mulsd   %xmm6, %xmm8           /* R_i = s * lambda */

    maxsd   %xmm8, %xmm2           /* Rstar = max(Rstar, R_i) */

    incq    %rcx
    jmp     .Lloop

.Ldone:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm2, %xmm0           /* compare 0 vs Rstar */
    je      .Lzero

    movsd   %xmm4, %xmm0
    divsd   %xmm2, %xmm0
    ret

.Lzero:
    movsd   .Ldblmax(%rip), %xmm0
    ret

.section .rodata
.align 16
.Labs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.align 8
.Lone:
    .double 1.0
.Ldblmax:
    .quad 0x7fefffffffffffff
