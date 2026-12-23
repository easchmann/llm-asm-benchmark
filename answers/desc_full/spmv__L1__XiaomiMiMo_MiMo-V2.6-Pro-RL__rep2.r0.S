/*
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col, const double *val,
 *           const double *x, double *y);
 *
 * CSR sparse matrix - dense vector product (double precision).
 *
 *   for (i = 0; i < nrows; i++) {
 *       double s = 0.0;
 *       for (k = rowptr[i]; k < rowptr[i+1]; k++)
 *           s += val[k] * x[col[k]];      // exactly this order
 *       y[i] = s;
 *   }
 *
 * x86-64, System V AMD64 ABI, GNU assembler, AT&T syntax.
 * Only SSE2 scalar double instructions are used (no AVX-512, no FMA),
 * so no vzeroupper / upper-bank register handling is needed.
 *
 * Register map
 *   on entry : rdi = nrows, rsi = ncols, rdx = rowptr,
 *              rcx = col, r8 = val, r9 = x, 8(%rsp) = y
 *   in loop  : rdi = rows still to do
 *              rbx = rowptr   (points to rowptr[i])
 *              r12 = col      (points to the first nnz of row i)
 *              r13 = val      (points to the first nnz of row i)
 *              r14 = x        (base, never moves)
 *              r15 = y        (points to y[i])
 *              rax = number of nonzeros of row i still to process
 *              rcx = scratch (current column index)
 *              xmm4 = accumulator; xmm0..xmm3 = scratch products
 *
 * The row pointers are consumed left to right, and each row uses
 * exactly rowptr[i+1] - rowptr[i] entries of col/val, so col and val
 * can simply keep advancing; that always leaves them at the start of
 * the next row.
 *
 * Floating point: the accumulator is updated strictly in increasing k
 * order (the multiplies of a group are merely issued early), so the
 * results are bit-for-bit identical to a naive sequential C loop.  An
 * empty row yields +0.0, as in the C reference.
 */

        .text

        .globl  spmv
        .type   spmv, @function
        .p2align 4
spmv:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* 7th argument y was at 8(%rsp) on entry -> 48(%rsp) after 5 pushes */
        movq    48(%rsp), %r15           /* y      */
        movq    %rdx, %rbx               /* rowptr */
        movq    %rcx, %r12               /* col    */
        movq    %r8, %r13                /* val    */
        movq    %r9, %r14                /* x      */
        /* %rdi = nrows (remaining rows); %rsi = ncols is not needed */

        testq   %rdi, %rdi
        jle     .Lexit

        .p2align 4
.Lrow:
        xorpd   %xmm4, %xmm4             /* accumulator = 0.0 */

        movq    8(%rbx), %rax
        subq    (%rbx), %rax             /* rax = nnz of this row */
        cmpq    $4, %rax
        jb      .Ltail                   /* fewer than 4 entries */

        /*
         * Main loop: 4 nonzeros per iteration.  The four products are
         * computed first (they are independent) but the four additions
         * are issued in order, keeping the exact same rounding sequence
         * as the sequential C loop.
         */
        .p2align 4
.Lbody:
        movq    (%r12), %rcx
        movsd   (%r14,%rcx,8), %xmm0     /* x[col[k+0]] */
        mulsd   (%r13), %xmm0            /* * val[k+0]  */

        movq    8(%r12), %rcx
        movsd   (%r14,%rcx,8), %xmm1
        mulsd   8(%r13), %xmm1

        movq    16(%r12), %rcx
        movsd   (%r14,%rcx,8), %xmm2
        mulsd   16(%r13), %xmm2

        movq    24(%r12), %rcx
        movsd   (%r14,%rcx,8), %xmm3
        mulsd   24(%r13), %xmm3

        addsd   %xmm0, %xmm4             /* acc += ...  (in k order) */
        addsd   %xmm1, %xmm4
        addsd   %xmm2, %xmm4
        addsd   %xmm3, %xmm4

        addq    $32, %r12
        addq    $32, %r13
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Lbody

        .p2align 4
.Ltail:                                 /* 0..3 nonzeros left */
        testq   %rax, %rax
        je      .Lstore
.Ltail1:
        movq    (%r12), %rcx
        movsd   (%r14,%rcx,8), %xmm0
        mulsd   (%r13), %xmm0
        addsd   %xmm0, %xmm4

        addq    $8, %r12
        addq    $8, %r13
        decq    %rax
        jne     .Ltail1

.Lstore:
        movsd   %xmm4, (%r15)           /* y[i] */
        addq    $8, %r15
        addq    $8, %rbx                /* next rowptr entry */
        decq    %rdi
        jne     .Lrow

.Lexit:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
