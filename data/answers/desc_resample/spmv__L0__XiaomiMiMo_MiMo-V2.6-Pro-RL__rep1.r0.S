/*
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col,
 *           const double *val, const double *x,
 *           double *y);
 *
 * CSR sparse matrix-vector product:  y = A * x
 *
 * System V AMD64 calling convention:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8  = val,   r9  = x,     8(%rsp) = y
 *
 * The summation for each row is performed in the exact sequential order
 * of the given C code (multiply and add as separate operations, a single
 * accumulator), so the results are bitwise identical to that code.
 * Only baseline SSE2 (plus ordinary integer) instructions are used, no
 * callee-saved registers are touched, and no other routine is called.
 */

        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        /* ---- set up the row cursors ---------------------------------
         * The cursor for col/val starts at element rowptr[0]; afterwards it
         * advances by the number of nonzeros of every processed row, so it
         * always points at rowptr[i] of the current row i.  This is correct
         * even if rowptr[0] != 0.
         */
        movq    8(%rsp), %r10           /* r10 = y (output pointer)       */
        movq    (%rdx), %rax            /* rax = rowptr[0]                */
        leaq    (%rcx,%rax,8), %rcx     /* rcx = col  cursor              */
        leaq    (%r8,%rax,8), %r8       /* r8  = val  cursor              */

        .align  16
.Lrow:
        /* n = rowptr[i+1] - rowptr[i]  */
        movq    8(%rdx), %rax
        subq    (%rdx), %rax
        addq    $16, %rdx               /* rowptr cursor for the next row */

        xorpd   %xmm0, %xmm0            /* s = 0.0 */

        testq   %rax, %rax
        jz      .Lstore                 /* empty row -> y[i] = 0.0        */

        /* ---- inner loop over the nonzeros of this row ----------------
         * s = s + val[k] * x[col[k]], accumulated strictly in order.
         */
        .align  16
.Lnz:
        movq    (%rcx), %r11            /* r11 = col[k]                   */
        movsd   (%r8), %xmm1            /* xmm1 = val[k]                  */
        movsd   (%r9,%r11,8), %xmm2     /* xmm2 = x[col[k]]               */
        mulsd   %xmm2, %xmm1            /* val[k] * x[col[k]]             */
        addsd   %xmm1, %xmm0            /* s += ...                       */
        addq    $8, %rcx                /* advance col cursor             */
        addq    $8, %r8                 /* advance val cursor             */
        decq    %rax
        jnz     .Lnz

.Lstore:
        movsd   %xmm0, (%r10)           /* y[i] = s                       */
        addq    $8, %r10
        decq    %rdi                    /* --nrows                        */
        jnz     .Lrow

        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
