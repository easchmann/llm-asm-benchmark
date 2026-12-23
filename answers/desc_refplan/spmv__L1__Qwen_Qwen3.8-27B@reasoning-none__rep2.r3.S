    .text
    .globl spmv
    .type spmv, @function

spmv:
    /*
     * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
     *           const double *val, const double *x, double *y)
     *
     * System V ABI:
     *   rdi = nrows
     *   rsi = ncols
     *   rdx = rowptr
     *   rcx = col
     *   r8  = val
     *   r9  = x
     *   [rsp+8] = y
     */

    /* Load y from stack */
    movq    8(%rsp), %r10        /* r10 = y */

    /* Outer loop: for each row */
    testq   %rdi, %rdi
    jle     .Ldone

    xorps   %xmm0, %xmm0         /* sum = 0.0 */

.Louter:
    /* Load rowptr[i] and rowptr[i+1] */
    movq    (%rdx), %rax         /* rax = start = rowptr[i] */
    movq    8(%rdx), %rsi        /* rsi = end = rowptr[i+1] */

    /* Initialize sum to 0.0 */
    xorps   %xmm0, %xmm0

    /* Inner loop: for k = rax to rsi-1 */
    cmpq    %rax, %rsi
    jge     .Lrowdone

.Linner:
    /* Load col[k] */
    movq    (%rcx,%rax,8), %r11  /* r11 = col[k] */

    /* Load x[col[k]] */
    movsd   (%r9,%r11,8), %xmm1  /* xmm1 = x[col[k]] */

    /* Load val[k] */
    movsd   (%r8,%rax,8), %xmm2  /* xmm2 = val[k] */

    /* sum += val[k] * x[col[k]] */
    mulsd   %xmm1, %xmm2         /* xmm2 = val[k] * x[col[k]] */
    addsd   %xmm2, %xmm0         /* xmm0 = sum */

    /* Increment k */
    incq    %rax

    /* Check if we're done with this row */
    cmpq    %rsi, %rax
    jl      .Linner

.Lrowdone:
    /* Store y[i] = sum */
    movsd   %xmm0, (%r10)

    /* Advance pointers and decrement row counter */
    addq    $8, %rdx             /* rowptr += 1 */
    addq    $8, %r10             /* y += 1 */
    decq    %rdi

    /* Check if we're done with all rows */
    testq   %rdi, %rdi
    jg      .Louter

.Ldone:
    ret

    .size spmv, .-spmv
