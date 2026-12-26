/*
 *  void spmv(long nrows, long ncols,
 *            const long *rowptr, const long *col,
 *            const double *val, const double *x, double *y)
 *
 *  y = M *x, M sparse in CSR format.
 *
 *  System V AMD64 calling convention (y is the 7th argument, hence on the
 *  stack at 8(%rsp) on entry):
 *
 *      rdi = nrows          rsi = ncols          rdx = rowptr
 *      rcx = col            r8  = val            r9  = x
 *      8(%rsp) = y
 *
 *  All registers used below are caller-saved, so no prologue/epilogue
 *  saving is needed and no call is performed.
 *
 *  y[i] = sum_{j = rowptr[i] .. rowptr[i+1]-1} val[j] * x[col[j]]
 *
 *  The sum of one row is accumulated in a single SSE2 double accumulator
 *  (xmm1), performing one multiply and one add per stored element.  This
 *  reproduces the finite-precision result of the plain scalar C loop
 *  bit-for-bit: the same order of additions, one rounding per summand and
 *  no FMA / no re-association.  (Rows may be empty -> store +0.0.)
 */

        .text
        .globl  spmv
        .type   spmv, @function
        .p2align 4
spmv:
        movq    8(%rsp), %r10           /* r10 = y (cursor)               */
        testq   %rdi, %rdi
        jle     .Lret                   /* nrows >= 1 per spec, be safe   */

        .p2align 4
.Lrow:
        movq    (%rdx), %rax            /* rax = rowptr[i]       = j      */
        movq    8(%rdx), %r11           /* r11 = rowptr[i+1]     = end    */
        pxor    %xmm1, %xmm1            /* acc = +0.0                     */
        cmpq    %r11, %rax
        jge     .Lstore                 /* empty row -> y[i] = 0.0        */

        .p2align 4
.Lbody:
        movq    (%rcx,%rax,8), %rsi     /* rsi = col[j]                   */
        movsd   (%r8,%rax,8), %xmm0     /* t   = val[j]                   */
        mulsd   (%r9,%rsi,8), %xmm0     /* t   = val[j] * x[col[j]]       */
        addsd   %xmm0, %xmm1            /* acc += t                       */
        incq    %rax                    /* j++                            */
        cmpq    %rax, %r11              /* end > j ?                      */
        jg      .Lbody
.Lstore:
        movsd   %xmm1, (%r10)           /* y[i] = acc                     */
        addq    $8, %r10                /* advance y cursor               */
        addq    $8, %rdx                /* advance rowptr cursor          */
        decq    %rdi                    /* one row done                   */
        jg      .Lrow
.Lret:
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
