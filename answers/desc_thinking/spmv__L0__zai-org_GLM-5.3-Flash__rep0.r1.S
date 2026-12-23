/* call-id: 578006 */
/*
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * Sparse matrix-vector multiply, CSR format:
 *   y[i] = sum_k val[k] * x[col[k]]   for rowptr[i] <= k < rowptr[i+1]
 *
 * System V AMD64 ABI:
 *   rdi = nrows    rsi = ncols    rdx = rowptr   rcx = col
 *   r8  = val      r9  = x        8(%rsp) = y
 *
 * Register usage:
 *   %rdi : rows remaining (counts down)
 *   %rdx : current rowptr entry  (rowptr[i]; advances 8 bytes per row,
 *          since row i and row i+1 share the entry rowptr[i+1])
 *   %rsi : current y[]
 *   %rcx : col[] base
 *   %r8  : val[] base
 *   %r9  : x[] base
 *   %rax : k (running index over nonzeros)
 *   %r11 : end of row i's nonzeros
 *   %r10 : scratch (column index)
 *   %xmm0: row accumulator s
 *   %xmm1: scratch product
 */

    .text
    .p2align 4
    .globl spmv
    .type   spmv, @function
spmv:
    /* Load y pointer (7th argument) from stack. */
    movq    8(%rsp), %rsi           /* %rsi = y (ncols is not needed)   */

    testq   %rdi, %rdi              /* nrows == 0? (spec says >= 1,     */
    je      .Ldone                  /*  but be safe)                    */

    .p2align 4
.Lrow_loop:
    movq    (%rdx), %rax            /* k = rowptr[i]                    */
    movq    8(%rdx), %r11           /* end = rowptr[i+1]                */
    addq    $8, %rdx                /* advance one long in rowptr       */
    vxorpd  %xmm0, %xmm0, %xmm0     /* s = 0.0                          */

    .p2align 4
.Lnz_loop:                          /* for (; k < end; k++)             */
    cmpq    %r11, %rax
    jge     .Lstore                 /* k >= end -> row finished         */

    movsd   (%r8,%rax,8), %xmm1     /* val[k]                           */
    movq    (%rcx,%rax,8), %r10     /* col[k]                           */
    mulsd   (%r9,%r10,8), %xmm1     /* val[k] * x[col[k]]               */
    addsd   %xmm1, %xmm0            /* s += ...                         */

    incq    %rax
    jmp     .Lnz_loop

.Lstore:
    movsd   %xmm0, (%rsi)           /* y[i] = s                         */

    addq    $8, %rsi                /* advance y                        */
    decq    %rdi                    /* one row done                     */
    jne     .Lrow_loop

.Ldone:
    ret
    .size   spmv, .-spmv
