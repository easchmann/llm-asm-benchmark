/*
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * x86-64 System V:
 *   rdi = nrows
 *   rsi = ncols
 *   rdx = rowptr
 *   rcx = col
 *   r8  = val
 *   r9  = x
 *   8(%rsp) = y
 */

    .text
    .globl spmv
    .type spmv, @function

spmv:
    /*
     * Register plan:
     *   rdi = nrows (loop counter)
     *   rdx = rowptr
     *   rcx = col
     *   r8  = val
     *   r9  = x
     *   r10 = y (loaded from stack)
     *
     * Inner loop:
     *   rax = k (current index in col/val arrays)
     *   r11 = col[k]
     *   r12 = end (rowptr[i+1])
     *
     * We use caller-saved registers only: rax, rcx, rdx, rsi, rdi,
     * r8-r11. We must NOT clobber rbx, rbp, rsp, r12-r15.
     *
     * We use rax for k, r11 for col[k], r12 for end.
     * For the sum, we use xmm0.
     * For temporaries, we use xmm1.
     */

    movq    8(%rsp), %r10       /* r10 = y */

.Louter:
    testq   %rdi, %rdi
    jle     .Ldone

    /* Load rowptr[i] and rowptr[i+1] */
    movq    (%rdx), %rax         /* rax = k = rowptr[i] */
    movq    8(%rdx), %r12        /* r12 = end = rowptr[i+1] */

    /* Initialize sum to 0.0 */
    xorps   %xmm0, %xmm0

    /* Inner loop: for k = rax to r12-1 */
.Linner:
    cmpq    %rax, %r12
    jge     .Lrowdone

    /* Load col[k] */
    movq    (%rcx,%rax,8), %r11  /* r11 = col[k] */

    /* Load x[col[k]] into xmm1 */
    movsd   (%r9,%r11,8), %xmm1

    /* Load val[k] into xmm2 (use xmm2 as temp) */
    movsd   (%r8,%rax,8), %xmm2

    /* sum += val[k] * x[col[k]] */
    mulsd   %xmm1, %xmm2         /* xmm2 = val[k] * x[col[k]] */
    addsd   %xmm2, %xmm0         /* xmm0 = sum */

    /* Increment k */
    incq    %rax

    jmp     .Linner

.Lrowdone:
    /* Store y[i] = sum */
    movsd   %xmm0, (%r10)

    /* Advance pointers and decrement row counter */
    addq    $8, %rdx             /* rowptr += 1 */
    addq    $8, %r10             /* y += 1 */
    decq    %rdi

    jmp     .Louter

.Ldone:
    ret

    .size spmv, .-spmv
