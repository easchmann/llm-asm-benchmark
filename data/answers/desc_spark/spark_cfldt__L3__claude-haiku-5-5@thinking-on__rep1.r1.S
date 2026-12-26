/* double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * Arguments (System V AMD64):
 *   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
 * Return: xmm0
 *
 * Per cell i:  a_i = |u| + sqrt(gamma * p / rho)
 * Result:      rate = max_i(a_i) * (1/dx)
 *              return DBL_MAX if rate == 0, else cfl / rate
 *
 * Since fl(a * inv) is monotone in a, max_i(a_i * inv) == max_i(a_i) * inv.
 *
 * All comments use C-style delimiters so the C preprocessor does not
 * interpret any line as a directive.
 */

        .section .rodata
        .align 8
.Lone:
        .quad 0x3ff0000000000000        /* 1.0 */
.Ldblmax:
        .quad 0x7fefffffffffffff        /* DBL_MAX */

        .text
        .globl spark_cfldt
        .type  spark_cfldt, @function
spark_cfldt:
        /* xmm2 = 1.0 / dx */
        movsd   .Lone(%rip), %xmm2
        divsd   %xmm0, %xmm2

        /* xmm6 = absolute-value mask (low lane used) */
        movabsq $0x7fffffffffffffff, %rax
        movq    %rax, %xmm6

        /* xmm3 = running maximum of a_i, starts at 0.0 */
        xorpd   %xmm3, %xmm3

        /* rcx = pointer to current cell, r8 = cell counter */
        movq    %rsi, %rcx
        xorl    %r8d, %r8d

        testq   %rdi, %rdi
        jle     .Lafter_loop

.Lloop:
        movsd   8(%rcx), %xmm4          /* u (x-velocity, index 1) */
        andpd   %xmm6, %xmm4            /* |u| */

        movsd   32(%rcx), %xmm5         /* p (pressure, index 4) */
        movsd   40(%rcx), %xmm7         /* gamma (index 5) */
        mulsd   %xmm5, %xmm7            /* gamma * p */
        movsd   (%rcx), %xmm5           /* rho (index 0) */
        divsd   %xmm5, %xmm7            /* gamma * p / rho */
        sqrtsd  %xmm7, %xmm7            /* c = sound speed */

        addsd   %xmm4, %xmm7            /* a = |u| + c */
        maxsd   %xmm7, %xmm3            /* running max */

        addq    $56, %rcx               /* next cell (7 doubles) */
        incq    %r8
        cmpq    %rdi, %r8
        jb      .Lloop

.Lafter_loop:
        /* xmm3 = rate = max_a * (1/dx) */
        mulsd   %xmm2, %xmm3

        /* if rate == 0 return DBL_MAX; NaN takes the divide path */
        xorpd   %xmm4, %xmm4
        ucomisd %xmm4, %xmm3
        jne     .Lnonzero
        jp      .Lnonzero
        movsd   .Ldblmax(%rip), %xmm0
        ret

.Lnonzero:
        movapd  %xmm1, %xmm0            /* cfl */
        divsd   %xmm3, %xmm0            /* cfl / rate */
        ret

        .size   spark_cfldt, .-spark_cfldt

        .section .note.GNU-stack,"",@progbits
