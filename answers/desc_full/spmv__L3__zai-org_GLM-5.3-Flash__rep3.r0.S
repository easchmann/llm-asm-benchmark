# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 register mapping on entry:
#   rdi = nrows        rsi = ncols       rdx = rowptr
#   rcx = col          r8  = val         r9  = x
#   8(%rsp) = y (7th argument, on the stack)
#
# Implementation notes:
#  - ncols is never needed, so rsi is reused as the walking pointer into y.
#  - rdx walks rowptr (consuming pairs), rcx walks col, r8 walks val.
#    Because row i's end index (rowptr[i+1]) equals row i+1's start index,
#    adding start to rcx/r8 each iteration keeps them correctly positioned
#    cumulatively, including across empty rows (where nothing is added).
#  - xmm0 accumulates the dot product of one row; xmm1 is a scratch lane.
#  - Leaf function: no stack frame, no callee-saved registers clobbered.

    .text
    .globl spmv
    .type spmv, @function
spmv:
    movq    8(%rsp), %rsi          /* rsi = y (ncols is unused) */

.Lrow_loop:
    movq    (%rdx), %r11           /* start = rowptr[i]     */
    movq    8(%rdx), %rax          /* end   = rowptr[i+1]   */
    addq    $8, %rdx               /* advance rowptr        */
    leaq    (%rcx,%r11,8), %rcx    /* rcx -> &col[start]    */
    leaq    (%r8,%r11,8), %r8      /* r8  -> &val[start]    */
    subq    %r11, %rax             /* rax = nnz in this row */
    xorpd   %xmm0, %xmm0           /* accumulator = 0.0     */
    testq   %rax, %rax
    jz      .Lstore                /* empty row -> y = 0.0  */

.Linner:
    movq    (%rcx), %r10           /* c = col[k]            */
    movsd   (%r8), %xmm1           /* v = val[k]            */
    mulsd   (%r9,%r10,8), %xmm1    /* v *= x[c]             */
    addsd   %xmm1, %xmm0           /* acc += v              */
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rax
    jnz     .Linner

.Lstore:
    movsd   %xmm0, (%rsi)          /* y[i] = acc            */
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lrow_loop

    ret
    .size spmv, .-spmv
