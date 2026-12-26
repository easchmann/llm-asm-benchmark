/* spark_cfldt: CFL time-step limit over n cells.
 *
 * long n        -> %rdi
 * const double *q -> %rsi
 * double dx     -> %xmm0
 * double cfl    -> %xmm1
 * return        -> %xmm0
 *
 * Per cell i (q[7*i+v]):
 *   rate = (|u| + sqrt(gamma*p/rho)) * (1/dx)
 *   if (rate > maxrate) maxrate = rate
 * return cfl/maxrate if maxrate != 0, else DBL_MAX
 */

        .text
        .globl  spark_cfldt
        .type   spark_cfldt, @function

spark_cfldt:
        /* xmm2 = inv = 1.0 / dx (computed once, as in the reference) */
        movabsq $0x3ff0000000000000, %rax      /* 1.0 */
        movq    %rax, %xmm2
        divsd   %xmm0, %xmm2

        movapd  %xmm1, %xmm3                   /* xmm3 = cfl */
        xorpd   %xmm4, %xmm4                   /* xmm4 = maxrate = 0.0 */
        movabsq $0x7fffffffffffffff, %rax      /* |x| mask */
        movq    %rax, %xmm5

        xorl    %ecx, %ecx                     /* i = 0 */
        jmp     .Lcheck

.Lloop:
        /* rdx = &q[7*i] (byte offset 56*i) */
        movq    %rcx, %rax
        imulq   $56, %rax, %rax
        leaq    (%rsi,%rax), %rdx

        movsd   8(%rdx), %xmm6                 /* u = q[7i+1] */
        andpd   %xmm5, %xmm6                   /* |u| */

        movsd   32(%rdx), %xmm7                /* p = q[7i+4] */
        mulsd   40(%rdx), %xmm7                /* gamma*p, gamma = q[7i+5] */
        divsd   (%rdx), %xmm7                  /* /rho, rho = q[7i+0] */
        sqrtsd  %xmm7, %xmm7                   /* c = sqrt(gamma*p/rho) */

        addsd   %xmm7, %xmm6                   /* |u| + c */
        mulsd   %xmm2, %xmm6                   /* rate = (|u|+c) * (1/dx) */

        /* if (rate > maxrate) maxrate = rate; NaN-safe:
           maxsd dst,src returns src unless dst > src.
           Here dst = rate, src = maxrate -> rate > maxrate ? rate : maxrate */
        maxsd   %xmm4, %xmm6
        movapd  %xmm6, %xmm4

        incq    %rcx
.Lcheck:
        cmpq    %rdi, %rcx
        jl      .Lloop

        /* if maxrate == 0 (ordered-equal) return DBL_MAX */
        xorpd   %xmm8, %xmm8
        ucomisd %xmm8, %xmm4
        jne     .Lnonzero
        jp      .Lnonzero
        movabsq $0x7fefffffffffffff, %rax      /* DBL_MAX */
        movq    %rax, %xmm0
        ret

.Lnonzero:
        movapd  %xmm3, %xmm0                   /* cfl */
        divsd   %xmm4, %xmm0                   /* cfl / maxrate */
        ret

        .size   spark_cfldt, .-spark_cfldt

        .section .note.GNU-stack,"",@progbits
