    .text
    .globl spark_cfldt
    .type spark_cfldt,@function

/* double spark_cfldt(long n, const double *q, double dx, double cfl)
   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl */

spark_cfldt:
    xorpd   %xmm8, %xmm8
    testq   %rdi, %rdi
    jle     .Lempty

    movsd   .Lone(%rip), %xmm3
    divsd   %xmm0, %xmm3          /* xmm3 = inv = 1.0 / dx */
    movsd   %xmm8, %xmm4          /* xmm4 = maxrate = 0.0 */

    xorq    %rcx, %rcx            /* i = 0 */

.Lloop:
    movq    %rcx, %rax
    imulq   $7, %rax, %rax
    leaq    (%rsi,%rax,8), %rdx   /* c = q + 7*i */

    movsd   8(%rdx), %xmm5        /* c[VELX] */
    movapd  %xmm5, %xmm6
    andpd   .Labsmask(%rip), %xmm6 /* xmm6 = |velx| = u */

    movsd   32(%rdx), %xmm7       /* c[GAMC] */
    mulsd   16(%rdx), %xmm7       /* c[GAMC]*c[PRES] */
    movsd   (%rdx), %xmm9         /* c[DENS] */
    divsd   %xmm9, %xmm7          /* c[GAMC]*c[PRES]/c[DENS] */
    sqrtsd  %xmm7, %xmm7          /* sqrt(...) */

    addsd   %xmm6, %xmm7          /* u + sqrt(...) */
    mulsd   %xmm3, %xmm7          /* rate = (...) * inv */

    movsd   %xmm7, %xmm10
    mulsd   %xmm1, %xmm10         /* rate*cfl */
    movsd   %xmm4, %xmm11
    mulsd   %xmm1, %xmm11         /* maxrate*cfl */
    comisd  %xmm11, %xmm10
    jbe     .Lskip
    movsd   %xmm7, %xmm4          /* maxrate = rate */
.Lskip:

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

    ucomisd %xmm8, %xmm4
    jne     .Lnonzero
    jp      .Lnonzero
    movsd   .Ldblmax(%rip), %xmm0
    ret

.Lnonzero:
    movsd   %xmm1, %xmm0
    divsd   %xmm4, %xmm0
    ret

.Lempty:
    movsd   .Ldblmax(%rip), %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
.Lone:
    .double 1.0
.Ldblmax:
    .quad 0x7fefffffffffffff
