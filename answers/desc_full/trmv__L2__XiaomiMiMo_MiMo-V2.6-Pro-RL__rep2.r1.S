/*
 * trmv.S
 *
 * void trmv(long n, const double *L, const double *x, double *y);
 *
 * Computes y = L*x, where L is an n x n lower triangular matrix (the
 * diagonal is used, entries with j > i must be ignored) stored row-major:
 * element L[i][j] lives at L[i*n + j].
 *
 * System V AMD64 ABI:
 *      %rdi -> n
 *      %rsi -> L
 *      %rdx -> x
 *      %rcx -> y
 *
 * Each row dot product is accumulated in exactly the same order as the
 * obvious scalar loop (j = 0, 1, ..., i), i.e. the running sum is built by
 * one multiply and one add per element, so the results match a naive
 * reference computation bit for bit.  The loop is unrolled for speed
 * without changing that accumulation order.
 */

        .text
        .globl  trmv
        .type   trmv, @function
        .p2align 4
trmv:
        test    %rdi, %rdi
        jle     .Ldone

        xor     %r8d, %r8d              /* i = 0 (row index)        */

.Lrow:
        mov     %rsi, %r9               /* r9  -> first element of row i */
        mov     %rdx, %r10              /* r10 -> x[0]                   */
        lea     1(%r8), %rax            /* rax = i+1 = number of used
                                           elements of row i             */

        xorpd   %xmm0, %xmm0            /* accumulator for row i         */

        cmp     $8, %rax
        jb      .Lremaining

        .p2align 4
.Lloop8:
        /* load 8 row elements and 8 x elements */
        movsd   0(%r9), %xmm1
        movsd   8(%r9), %xmm2
        movsd   16(%r9), %xmm3
        movsd   24(%r9), %xmm4
        movsd   32(%r9), %xmm5
        movsd   40(%r9), %xmm6
        movsd   48(%r9), %xmm7
        movsd   56(%r9), %xmm8

        mulsd   0(%r10), %xmm1
        mulsd   8(%r10), %xmm2
        mulsd   16(%r10), %xmm3
        mulsd   24(%r10), %xmm4
        mulsd   32(%r10), %xmm5
        mulsd   40(%r10), %xmm6
        mulsd   48(%r10), %xmm7
        mulsd   56(%r10), %xmm8

        /* accumulate strictly in increasing j order */
        addsd   %xmm1, %xmm0
        addsd   %xmm2, %xmm0
        addsd   %xmm3, %xmm0
        addsd   %xmm4, %xmm0
        addsd   %xmm5, %xmm0
        addsd   %xmm6, %xmm0
        addsd   %xmm7, %xmm0
        addsd   %xmm8, %xmm0

        add     $64, %r9
        add     $64, %r10
        sub     $8, %rax
        cmp     $8, %rax
        jae     .Lloop8

.Lremaining:
        test    %rax, %rax
        jz      .Lstore

.Ltail:
        movsd   (%r9), %xmm1
        mulsd   (%r10), %xmm1
        addsd   %xmm1, %xmm0

        add     $8, %r9
        add     $8, %r10
        sub     $1, %rax
        jnz     .Ltail

.Lstore:
        movsd   %xmm0, (%rcx)           /* y[i] = sum            */

        add     $8, %rcx                /* next y element        */
        lea     (%rsi, %rdi, 8), %rsi   /* L += n  (next row)    */
        add     $1, %r8                 /* i++                   */
        cmp     %rdi, %r8
        jb      .Lrow

.Ldone:
        ret

        .size   trmv, .-trmv

        .section        .note.GNU-stack,"",@progbits
