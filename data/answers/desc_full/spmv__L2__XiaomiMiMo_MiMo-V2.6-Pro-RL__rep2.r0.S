/*
 * spmv -- sparse matrix-vector product (CSR format)
 *
 *   void spmv(long nrows, long ncols, const long *rowptr,
 *             const long *col, const double *val,
 *             const double *x, double *y);
 *
 * Computes y = M*x, where M is an nrows x ncols matrix whose non-zero
 * entries of row i sit at positions rowptr[i] .. rowptr[i+1]-1 of
 * col[] (column index) and val[] (value).  Rows may be empty.
 *
 * System V AMD64 arguments:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8 = val, r9 = x, 8(%rsp) (at entry) = y
 *
 * Register allocation
 *   rdi  : rows still to process
 *   rdx  : &rowptr[i]                        (walking pointer)
 *   rcx  : col base  (prologue only), then &col[kend-4] (main loop bound)
 *   rdx  : &rowptr[i]                        (walking pointer)
 *   r8   : (char*)val - (char*)col           (reaching val[k] from &col[k])
 *   r9   : x base
 *   rbx  : &y[i]                             (walking pointer, callee saved)
 *   r10  : &col[k]                           (walking pointer)
 *   rax  : &col[kend]                        (end of the row)
 *   rsi  : scratch (column index)
 *   xmm0..xmm3 : accumulators, xmm4 : scratch
 *
 * The inner loop processes 4 non-zeros per iteration onto 4 independent
 * accumulators (keeps the add/multiply pipelines full); the remaining
 * 0..3 non-zeros are handled by the tail code, then the accumulators are
 * combined and stored to y[i].
 * Only SSE2 instructions are used, so no AVX/SSE transition penalties.
 */

        .text
        .globl  spmv
        .type   spmv, @function
        .p2align 4
spmv:
        pushq   %rbx
        movq    16(%rsp), %rbx              /* rbx = y */

        subq    %rcx, %r8                   /* r8 = val - col (byte delta) */

        .p2align 4
.Lrow:
        movq    (%rdx), %rsi                /* k    = rowptr[i]   */
        movq    8(%rdx), %rax               /* kend = rowptr[i+1] */
        addq    $8, %rdx                    /* advance to rowptr[i+1] */

        leaq    (%rcx,%rsi,8), %r10         /* r10 = &col[k]      */
        leaq    (%rcx,%rax,8), %rax         /* rax = &col[kend]   */
        leaq    -32(%rax), %rcx             /* loop bound: 4 elements before end */

        xorps   %xmm0, %xmm0
        xorps   %xmm1, %xmm1
        xorps   %xmm2, %xmm2
        xorps   %xmm3, %xmm3

        cmpq    %rcx, %r10                  /* at least 4 non-zeros in this row? */
        ja      .Ltail1

        .p2align 4
.Lloop4:
        movq     (%r10),       %rsi
        movsd    (%r10,%r8),   %xmm4        /* val[k]        */
        mulsd   (%r9,%rsi,8),  %xmm4        /* * x[col[k]]   */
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
        cmpq    %rcx, %r10
        jbe     .Lloop4

        /* 0 .. 3 non-zeros left */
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
