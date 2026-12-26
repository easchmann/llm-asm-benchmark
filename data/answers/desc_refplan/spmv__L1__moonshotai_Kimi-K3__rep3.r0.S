/* spmv: y = A*x for a CSR sparse matrix
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8  = val,   r9  = x,     y on stack at 8(%rsp)
 */
    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    movq    8(%rsp), %r10           /* r10 = y (7th argument, passed on stack) */

.Lrow_test:
    testq   %rdi, %rdi              /* while (nrows > 0) */
    jle     .Ldone

    movq    (%rdx), %rax            /* rax = k   = rowptr[i]   */
    movq    8(%rdx), %rsi           /* rsi = end = rowptr[i+1] */
    vxorpd  %xmm0, %xmm0, %xmm0     /* sum = 0.0 */
    jmp     .Linner_test

.Linner:
    movq    (%rcx,%rax,8), %r11     /* r11 = col[k]          */
    vmovsd  (%r8,%rax,8), %xmm1     /* xmm1 = val[k]         */
    vmulsd  (%r9,%r11,8), %xmm1, %xmm1  /* xmm1 = val[k] * x[col[k]] */
    vaddsd  %xmm1, %xmm0, %xmm0     /* sum += val[k] * x[col[k]]   */
    incq    %rax                    /* k++ */

.Linner_test:
    cmpq    %rsi, %rax              /* while (k < end); skipped for empty rows */
    jl      .Linner

    vmovsd  %xmm0, (%r10)           /* y[i] = sum (always written) */
    addq    $8, %rdx                /* rowptr++ */
    addq    $8, %r10                /* y++ */
    decq    %rdi                    /* nrows-- */
    jmp     .Lrow_test

.Ldone:
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
