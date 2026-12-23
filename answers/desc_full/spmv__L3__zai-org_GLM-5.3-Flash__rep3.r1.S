# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 register mapping on entry:
#   rdi = nrows        rsi = ncols       rdx = rowptr
#   rcx = col          r8  = val         r9  = x
#   8(%rsp) = y (7th argument, on the stack)
#
# Implementation notes:
#   - ncols is never needed, so rsi is reused as the walking pointer into y.
#   - rdx walks rowptr (one entry per row), rax holds the nnz count of the
#     current row, r10 holds the column index.
#   - Loop invariants: at the top of each row iteration, rcx and r8 point to
#     &col[rowptr[i]] and &val[rowptr[i]].  The inner loop advances them by
#     8 bytes per nonzero, which leaves them at &col[rowptr[i+1]] /
#     &val[rowptr[i+1]] for the next iteration.  Empty rows (nnz == 0)
#     advance nothing, which is exactly right since rowptr[i+1] == rowptr[i]
#     in that case.  The pointers are prepared once before the loop so that
#     no start-offset is ever added more than once.
#   - xmm0 accumulates the dot product of one row; xmm1 is a scratch lane.
#   - Leaf function: no stack frame, no callee-saved registers clobbered.

    .text
    .globl spmv
    .type spmv, @function
spmv:
    movq    8(%rsp), %rsi          /* rsi = y (ncols is unused) */

    /* Set up the invariant for row 0: rcx/r8 -> col/val + rowptr[0] */
    movq    (%rdx), %r11           /* rowptr[0] */
    leaq    (%rcx,%r11,8), %rcx
    leaq    (%r8,%r11,8), %r8

.Lrow_loop:
    movq    (%rdx), %r11           /* start = rowptr[i]                  */
    movq    8(%rdx), %rax          /* end   = rowptr[i+1]                */
    addq    $8, %rdx               /* advance rowptr                     */
    subq    %r11, %rax             /* rax = nnz in this row              */
    xorpd   %xmm0, %xmm0           /* accumulator = 0.0                  */
    testq   %rax, %rax
    jz      .Lstore                /* empty row -> y = 0.0               */

.Linner:
    movq    (%rcx), %r10           /* c = col[k]                         */
    movsd   (%r8), %xmm1           /* v = val[k]                         */
    mulsd   (%r9,%r10,8), %xmm1    /* v *= x[c]                          */
    addsd   %xmm1, %xmm0           /* acc += v                           */
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rax
    jnz     .Linner

.Lstore:
    movsd   %xmm0, (%rsi)          /* y[i] = acc                         */
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lrow_loop

    ret
    .size spmv, .-spmv
