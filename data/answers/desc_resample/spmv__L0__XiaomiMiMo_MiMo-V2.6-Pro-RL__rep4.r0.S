/*
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * y = A*x for a sparse matrix A stored in CSR format:
 *
 *   for (i = 0; i < nrows; i++) {
 *       double s = 0.0;
 *       for (k = rowptr[i]; k < rowptr[i+1]; k++)
 *           s += val[k] * x[col[k]];
 *       y[i] = s;
 *   }
 *
 * System V AMD64 ABI arguments:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8  = val,   r9  = x,      8(%rsp) = y
 *
 * Registers used:
 *   rdi  nrows (loop limit)      r10  y
 *   rsi  i                       r11  k
 *   rdx  rowptr                  r12  rowptr[i+1] (kend)
 *   rcx  col                     rax  scratch (column index)
 *   r8   val                     xmm0 accumulator s
 *   r9   x                       xmm1 scratch
 *
 * FP semantics: the accumulation is performed in exactly the C order with
 * separate mulsd/addsd (no FMA contraction, no re-association), hence the
 * result is bit identical to the reference scalar C loop.
 */

        .text
        .globl  spmv
        .type   spmv, @function
        .p2align 4
spmv:
        movq    8(%rsp), %r10           /* r10 = y (7th argument) */
        pushq   %r12                    /* keep callee-saved register */
        xorl    %esi, %esi              /* i = 0  (ncls unused) */

        .p2align 4
.Lrow:
        cmpq    %rdi, %rsi              /* i == nrows ? */
        jge     .Ldone

        movq    (%rdx,%rsi,8), %r11     /* k    = rowptr[i]    */
        movq    8(%rdx,%rsi,8), %r12    /* kend = rowptr[i+1]  */
        xorpd   %xmm0, %xmm0            /* s = 0.0             */
        cmpq    %r12, %r11
        jge     .Lstore                 /* empty row -> y[i] = 0.0 */

        .p2align 4
.Lcol:
        movq    (%rcx,%r11,8), %rax     /* j    = col[k]         */
        movsd   (%r8,%r11,8), %xmm1     /* xmm1 = val[k]         */
        mulsd   (%r9,%rax,8), %xmm1     /* xmm1 = val[k]*x[j]    */
        addsd   %xmm1, %xmm0            /* s   += val[k]*x[j]    */

        /* Prefetch x[col[k + 64]] to hide the latency of the (random)
           x accesses.  The look-ahead index is clamped to stay inside the
           current row, so the auxiliary load of col[] is always in bounds
           and the prefetch itself can never fault. */
        leaq    64(%r11), %rax
        cmpq    %r12, %rax
        cmovae  %r11, %rax              /* clamp to a valid index    */
        movq    (%rcx,%rax,8), %rax
        prefetcht0 (%r9,%rax,8)

        incq    %r11
        cmpq    %r12, %r11
        jl      .Lcol

.Lstore:
        movsd   %xmm0, (%r10,%rsi,8)    /* y[i] = s   */
        incq    %rsi
        jmp     .Lrow

.Ldone:
        popq    %r12
        ret

        .size   spmv, .-spmv

        .section        .note.GNU-stack,"",@progbits
