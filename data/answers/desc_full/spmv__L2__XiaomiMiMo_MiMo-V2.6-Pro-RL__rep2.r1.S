/*
 * spmv -- sparse matrix-vector product (CSR format)
 *
 *   void spmv(long nrows, long ncols, const long *rowptr,
 *             const long *col, const double *val,
 *             const double *x, double *y);
 *
 * Registers:
 *   rdi : rows remaining counter
 *   rdx : &rowptr[i]                 (walking pointer)
 *   rcx : col base pointer           (constant, preserved!).
 *   r8  : val - col byte delta       (constant)
 *   r9  : x base                     (constant)
 *   rbx : &y[i]                     (walking pointer, callee-saved)
 *   r10 : &col[k]                    (walking pointer)
 *   rax : &col[kend]                (end of current row)
 *   r11 : &col[kend] - 32           (loop bound for 4-wide loop)
 *   rsi : scratch (column index)
 */

        .text
        .globl  spmv
        .type   spmv, @function
        .p2align 4
spmv:
        pushq   %rbx
        movq    16(%rsp), %rbx              /* rbx = y  (7th arg) */

        subq    %rcx, %r8                   /* r8 = val - col (byte delta) */

        .p2align 4
.Lrow:
        movq    (%rdx), %rsi                /* k    = rowptr[i]   */
        movq    8(%rdx), %rax               /* kend = rowptr[i+1] */
        addq    $8, %rdx                    /* advance to rowptr[i+1] */

        leaq    (%rcx,%rsi,8), %r10         /* r10 = &col[k]      */
        leaq    (%rcx,%rax,8), %rax         /* rax = &col[kend]   */
        leaq    -32(%rax), %r11             /* r11 = bound for 4-wide loop */

        xorps   %xmm0, %xmm0
        xorps   %xmm1, %xmm1
        xorps   %xmm2, %xmm2
        xorps   %xmm3, %xmm3

        cmpq    %r11, %r10                  /* fewer than 4 nnz in this row? */
        ja      .Ltail1

        .p2align 4
.Lloop4:
        movq     (%r10),       %rsi
        movsd    (%r10,%r8),   %xmm4
        mulsd   (%r9,%rsi,8),  %xmm4
        addsd   %xmm4, %xmm0

        movq     8(%r10),      %rsi
        movsd    8(%r10,%r8),  %xmm4
        mulsd   (%r9,%rsi,8),  %xmm4
        addsd   %xmm4, %xmm1

        movq     16(%r10),     %rsi
        movsd    16(%r10,%r8), %xmm4
        mulsd   (%r9,%rsi,8),  %xmm4
        addsd   %xmm4, %xmm2

        movq     24(%r10),     %rsi
        movsd    24(%r10,%r8), %xmm4
        mulsd   (%r9,%rsi,8),  %xmm4
        addsd   %xmm4, %xmm3

        addq    $32, %r10
        cmpq    %r11, %r10
        jbe     .Lloop4

        /* 1 .. 3 non-zeros left */
.Ltail1:
        cmpq    %rax, %r10
        jae     .Lsum
        movq    (%r10), %rsi
        movsd   (%r10,%r8), %xmm4
        mulsd   (%r9,%rsi,8), %xmm4
        addsd   %xmm4, %xmm0
        addq    $8, %r10

.Ltail2:
        cmpq    %rax, %r10
        jae     .Lsum
        movq    (%r10), %rsi
        movsd   (%r10,%r8), %xmm4
        mulsd   (%r9,%rsi,8), %xmm4
        addsd   %xmm4, %xmm1
        addq    $8, %r10

.Ltail3:
        cmpq    %rax, %r10
        jae     .Lsum
        movq    (%r10), %rsi
        movsd   (%r10,%r8), %xmm4
        mulsd   (%r9,%rsi,8), %xmm4
        addsd   %xmm4, %xmm2

.Lsum:
        addsd   %xmm1, %xmm0
        addsd   %xmm3, %xmm2
        addsd   %xmm2, %xmm0
        movsd   %xmm0, (%rbx)               /* y[i] = row sum (0 for empty rows) */
        addq    $8, %rbx

        decq    %rdi
        jnz     .Lrow

        popq    %rbx
        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
