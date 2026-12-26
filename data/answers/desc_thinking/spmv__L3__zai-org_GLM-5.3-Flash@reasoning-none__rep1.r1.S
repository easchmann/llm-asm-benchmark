/* spmv — sparse matrix (CSR) times dense vector: y = A * x
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y);
 *
 * System V AMD64 arguments:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8  = val,   r9  = x,    8(%rsp) = y (7th argument, on the stack)
 *
 * Register plan (all caller-saved, no callee-saved register is touched):
 *   rdx = rowptr (advances one entry per row)
 *   rcx = col base   \  base pointers are NEVER modified; a per-row
 *   r8  = val base   /  index k addresses them as base + k*8, so each
 *   r9  = x                     row starts correctly at rowptr[i]
 *   r10 = rows remaining
 *   r11 = y (advances one double per row)
 *   rsi = k (running nonzero index), rdi = nonzeros left in this row
 *   rax = scratch for col entries, xmm0/xmm1 = row accumulators
 *
 * ncols is not needed: the column indices in col[] address x[] directly.
 * Empty rows simply store 0.0 into y[i].
 */
        .text
        .p2align 4
        .globl  spmv
        .type   spmv, @function
spmv:
        movq    8(%rsp), %r11          /* r11 = y (7th argument, on stack) */
        movq    %rdi, %r10             /* r10 = rows remaining             */

.Lrow:                                  /* ---- one row ------------------- */
        movq    (%rdx), %rsi           /* rsi = k = start index            */
        movq    8(%rdx), %rdi          /* rdi = end index                  */
        addq    $8, %rdx               /* advance rowptr                   */
        subq    %rsi, %rdi             /* rdi = count = end - start        */
        pxor    %xmm0, %xmm0           /* accumulator 0 = 0                */
        pxor    %xmm1, %xmm1           /* accumulator 1 = 0                */

.Lpair:                                 /* ---- two nonzeros per iteration  */
        cmpq    $2, %rdi
        jb      .Ltail                 /* fewer than 2 nonzeros left       */
        movq    (%rcx,%rsi,8), %rax    /* col[k]                           */
        movsd   (%r8,%rsi,8), %xmm2    /* val[k]                           */
        mulsd   (%r9,%rax,8), %xmm2    /* val[k]   * x[col[k]]             */
        movq    8(%rcx,%rsi,8), %rax   /* col[k+1]                         */
        movsd   8(%r8,%rsi,8), %xmm3   /* val[k+1]                         */
        mulsd   (%r9,%rax,8), %xmm3    /* val[k+1] * x[col[k+1]]           */
        addsd   %xmm2, %xmm0
        addsd   %xmm3, %xmm1
        addq    $2, %rsi               /* k += 2                           */
        subq    $2, %rdi               /* count -= 2                       */
        jmp     .Lpair

.Ltail:                                 /* ---- 0 or 1 nonzero left         */
        cmpq    $1, %rdi
        jb      .Ldone                 /* row was empty                    */
        movq    (%rcx,%rsi,8), %rax    /* col[k]                           */
        movsd   (%r8,%rsi,8), %xmm2    /* val[k]                           */
        mulsd   (%r9,%rax,8), %xmm2    /* val[k] * x[col[k]]               */
        addsd   %xmm2, %xmm0
.Ldone:
        addsd   %xmm1, %xmm0           /* combine the two accumulators     */
        movsd   %xmm0, (%r11)          /* y[i] = row sum                   */
        addq    $8, %r11
        decq    %r10
        jne     .Lrow
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
