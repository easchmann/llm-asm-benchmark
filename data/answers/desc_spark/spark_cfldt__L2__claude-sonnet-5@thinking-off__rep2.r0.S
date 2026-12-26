.text
.globl spark_cfldt
.type spark_cfldt,@function

spark_cfldt:
    /* rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl */
    xorpd   %xmm2, %xmm2          /* Rstar = 0 */
    movsd   %xmm0, %xmm3          /* save dx */
    movsd   %xmm1, %xmm4          /* save cfl */
    divsd   %xmm3, %xmm0          /* unused placeholder */
    /* compute lambda = 1/dx */
    movsd   %xmm3, %xmm5
    movsd   .Lone(%rip), %xmm6
    divsd   %xmm5, %xmm6          /* xmm6 = lambda = 1/dx */

    xorq    %rcx, %rcx            /* i = 0 */
    xorpd   %xmm2, %xmm2          /* Rstar = 0 */

.Lloop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    /* load cell i: offset = rcx*7*8 */
    movq    %rcx, %rax
    leaq    (%rax,%rax,2), %rax   /* rax = rcx*3 */
    leaq    (%rax,%rax,1), %rax   /* rax = rcx*6 */
    addq    %rcx, %rax            /* rax = rcx*7 */
    leaq    (%rsi,%rax,8), %rax   /* pointer to cell */

    movsd   (%rax), %xmm7         /* rho */
    movsd   8(%rax), %xmm8        /* u */
    movsd   32(%rax), %xmm9       /* p */
    movsd   40(%rax), %xmm10      /* gamma */

    mulsd   %xmm9, %xmm10         /* gamma*p */
    divsd   %xmm7, %xmm10         /* a2 = gamma*p/rho */
    sqrtsd  %xmm10, %xmm10        /* a = sqrt(a2) */

    /* |u| */
    andpd   .Labs_mask(%rip), %xmm8

    addsd   %xmm10, %xmm8         /* s = |u| + a */
    mulsd   %xmm6, %xmm8          /* R_i = s * lambda */

    /* if cfl*R_i > cfl*Rstar  i.e. R_i > Rstar (cfl>0) then Rstar = R_i */
    maxsd   %xmm8, %xmm2

    incq    %rcx
    jmp     .Lloop

.Ldone:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm2, %xmm0          /* compare 0 vs Rstar */
    je      .Lzero                /* Rstar == 0 */

    movsd   %xmm4, %xmm0
    divsd   %xmm2, %xmm0
    ret

.Lzero:
    movsd   .Ldblmax(%rip), %xmm0
    ret

.section .rodata
.align 16
.Lone:
    .double 1.0
.Labs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.align 8
.Ldblmax:
    .quad 0x7fefffffffffffff
