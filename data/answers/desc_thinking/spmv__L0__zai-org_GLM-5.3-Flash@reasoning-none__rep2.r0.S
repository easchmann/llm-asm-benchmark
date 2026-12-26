/*
 * spmv -- sparse matrix-vector product (CSR), y = A * x.
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64 argument registers:
 *   rdi = nrows   rsi = ncols   rdx = rowptr
 *   rcx = col     r8  = val     r9  = x
 *   y   = first stack argument  ->  at 8(%rsp) on entry
 *
 * call-id: 860897
 */
    .section .text
    .p2align 4
    .globl  spmv
    .type   spmv, @function

spmv:
    /* r10 = y (7th argument, passed on the stack) */
    movq    8(%rsp), %r10

    /* Point val/col at the first entry of row 0 (rowptr[0] may be > 0). */
    movq    (%rdx), %rax          /* rax = rowptr[0]                     */
    leaq    (%r8,%rax,8), %r8     /* r8  = val + rowptr[0]               */
    leaq    (%rcx,%rax,8), %rcx   /* rcx = col + rowptr[0]               */
    addq    $8, %rdx              /* rdx -> &rowptr[1]                   */

    /*
     * Row loop.
     * Invariant at the top of each iteration for row i:
     *   r8  = val + rowptr[i]   (walks through the row's nonzeros)
     *   rcx = col + rowptr[i]   (in lockstep with r8)
     *   rdx = &rowptr[i+1]
     *   rdi = rows remaining (starting with the current one)
     *   r10 = &y[i]
     */
.Lrow_loop:
    movq    (%rdx), %rax          /* rax = rowptr[i+1]                   */
    subq    -8(%rdx), %rax        /* rax = rowptr[i+1] - rowptr[i] = cnt */
    addq    $8, %rdx              /* rdx -> &rowptr[i+2] (next row)      */

    xorps   %xmm0, %xmm0          /* s = 0.0                             */
    testq   %rax, %rax
    jle     .Lstore               /* empty row -> y[i] = 0.0             */

    /*
     * Inner loop over the nonzeros of row i.
     * Strictly sequential accumulation (s += val[k]*x[col[k]], in order),
     * matching the reference C code bit for bit.
     */
.Lelem_loop:
    movq    (%rcx), %rsi          /* rsi = col[k] (ncols no longer used) */
    movsd   (%r8), %xmm1          /* xmm1 = val[k]                       */
    mulsd   (%r9,%rsi,8), %xmm1   /* xmm1 = val[k] * x[col[k]]           */
    addsd   %xmm1, %xmm0          /* s += val[k] * x[col[k]]             */
    addq    $8, %rcx              /* advance col pointer                 */
    addq    $8, %r8               /* advance val pointer                 */
    decq    %rax
    jne     .Lelem_loop

.Lstore:
    movsd   %xmm0, (%r10)         /* y[i] = s                            */
    addq    $8, %r10              /* advance y pointer                   */
    decq    %rdi                  /* one row done                        */
    jne     .Lrow_loop

    ret

    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
