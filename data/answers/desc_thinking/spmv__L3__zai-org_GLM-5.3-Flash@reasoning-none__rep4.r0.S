/*
 * spmv.S -- CSR sparse matrix-vector multiply  (y = A * x)
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y);
 *
 * System V AMD64 (Linux) calling convention:
 *   rdi = nrows
 *   rsi = ncols           (not needed: row bounds come from rowptr)
 *   rdx = rowptr          (nrows+1 entries, long)
 *   rcx = col             (nonzero column indices, long)
 *   r8  = val             (nonzero values, double)
 *   r9  = x               (dense input vector, double)
 *   8(%rsp) = y           (7th argument: first stack slot after the
 *                          return address; output vector, nrows entries)
 *
 * For each row i:
 *     y[i] = sum over k in [rowptr[i], rowptr[i+1]) of val[k] * x[col[k]]
 * Empty rows (rowptr[i] == rowptr[i+1]) yield 0.0.
 *
 * The per-row accumulation is done strictly one element at a time, in
 * natural order, so the rounding sequence is bit-for-bit identical to the
 * naive scalar C loop.  Only SSE2 instructions are used (allowed subset),
 * no calls are made, and all sizes are treated as runtime values.
 */

    .text
    .globl  spmv
    .type   spmv, @function
    .p2align 4

spmv:
    /* Fetch the 7th argument (y) from the stack. */
    movq    8(%rsp), %r10        /* r10 = y                                */

    testq   %rdi, %rdi           /* defensive guard: nrows == 0 -> done     */
    jle     .Ldone

    /*
     * Register roles:
     *   rdi : rows remaining
     *   rdx : current position in rowptr
     *   rcx : current position in col
     *   r8  : current position in val
     *   r9  : base of x (constant)
     *   r10 : current position in y
     *   r11 : nonzeros remaining in the current row
     *   rax : scratch (rowptr entries)
     *   rsi : scratch (column index, may clobber ncols -- unused)
     *   xmm0: row accumulator, xmm1: scratch
     */
.Lrow_loop:
    movq    (%rdx), %rax         /* rowptr[i]                              */
    movq    8(%rdx), %r11        /* rowptr[i+1]                            */
    addq    $8, %rdx             /* advance rowptr to row i+1              */
    subq    %rax, %r11           /* nnz = rowptr[i+1] - rowptr[i]          */
    pxor    %xmm0, %xmm0         /* acc = 0.0 (covers empty rows as well)   */
    jle     .Lstore              /* nnz <= 0: empty row -> store 0.0        */
                                 /* (pxor does not disturb EFLAGS)          */
.Linner_loop:
    movq    (%rcx), %rsi         /* idx = col[k]                           */
    movsd   (%r8), %xmm1         /* v   = val[k]                           */
    mulsd   (%r9,%rsi,8), %xmm1  /* v   = val[k] * x[idx]                  */
    addsd   %xmm1, %xmm0         /* acc += v                                */
    addq    $8, %rcx             /* advance col                             */
    addq    $8, %r8              /* advance val                             */
    subq    $1, %r11
    jne     .Linner_loop

.Lstore:
    movsd   %xmm0, (%r10)        /* y[i] = acc                              */
    addq    $8, %r10             /* advance y                               */
    subq    $1, %rdi
    jne     .Lrow_loop

.Ldone:
    ret

    .size   spmv, .-spmv

    /* Mark stack as non-executable for the linker. */
    .section .note.GNU-stack,"",@progbits
