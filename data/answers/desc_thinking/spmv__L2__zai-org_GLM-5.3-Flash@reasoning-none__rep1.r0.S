/*
 * spmv: y = M * x for the sparse matrix M given in CSR format.
 *
 * C prototype:
 *   void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *             const double *val, const double *x, double *y)
 *
 * System V AMD64 argument locations:
 *   rdi = nrows      rsi = ncols (not needed for CSR traversal)
 *   rdx = rowptr     rcx = col       r8 = val
 *   r9  = x          8(%rsp) = y  (7th argument, passed on the stack)
 *
 * For every row i (0 <= i < nrows):
 *   y[i] = sum_{p=rowptr[i]}^{rowptr[i+1]-1} val[p] * x[col[p]]
 *
 * Empty rows (rowptr[i] == rowptr[i+1]) produce y[i] = 0.0.
 * Only SSE2 instructions are used; no callee-saved registers are touched,
 * so no prologue/epilogue (other than reading y) is required.
 */

        .text
        .p2align 4
        .globl  spmv
        .type   spmv, @function
spmv:
        movq    8(%rsp), %r10          /* r10 = y (7th argument)      */

.Lrow_loop:                            /* ---------- one row --------- */
        pxor    %xmm0, %xmm0          /* acc = 0.0                   */
        movq    (%rdx), %rax          /* p = rowptr[i]   (start)     */
        movq    8(%rdx), %r11         /* e = rowptr[i+1] (end)       */
        addq    $8, %rdx              /* advance rowptr cursor       */
        cmpq    %rax, %r11
        jbe     .Lstore               /* e <= p: empty row -> 0.0    */

        leaq    -1(%r11), %r11        /* r11 = e - 1                 */
        cmpq    %r11, %rax
        jae     .Ltail                /* fewer than 2 nonzeros       */

        .p2align 4
.Lpair:                                /* ----- two nonzeros/pass ---- */
        movq    (%rcx,%rax,8), %rsi   /* c = col[p]                  */
        movsd   (%r9,%rsi,8), %xmm1   /* x[c]                        */
        mulsd   (%r8,%rax,8), %xmm1   /* *= val[p]                   */
        addsd   %xmm1, %xmm0
        movq    8(%rcx,%rax,8), %rsi  /* c = col[p+1]                */
        movsd   (%r9,%rsi,8), %xmm1   /* x[c]                        */
        mulsd   8(%r8,%rax,8), %xmm1  /* *= val[p+1]                 */
        addsd   %xmm1, %xmm0
        addq    $2, %rax
        cmpq    %r11, %rax
        jb      .Lpair                /* continue while p < e-1      */

.Ltail:                                /* ----- odd leftover element - */
        cmpq    %r11, %rax            /* p == e-1 ?                  */
        jne     .Lstore               /* p == e: nothing left        */
        movq    (%rcx,%rax,8), %rsi
        movsd   (%r9,%rsi,8), %xmm1
        mulsd   (%r8,%rax,8), %xmm1
        addsd   %xmm1, %xmm0

.Lstore:
        movsd   %xmm0, (%r10)         /* y[i] = acc                  */
        addq    $8, %r10              /* next element of y           */
        subq    $1, %rdi
        jne     .Lrow_loop
        ret

        .size   spmv, .-spmv
        .section .note.GNU-stack,"",@progbits
