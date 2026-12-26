/*
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * y = M*x for an nrows x ncols sparse matrix in CSR form.
 *
 * System V calling convention:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x
 *   y is the 7th argument -> 8(%rsp) on entry (return address at (%rsp))
 */

        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        movq    8(%rsp), %r10          /* r10 = y (advances one row at a time) */

        /* Only caller-saved registers are used; nothing is pushed. */
        /* rdi  = remaining rows                                   */
        /* rdx  = &rowptr[i]  (advances 8 bytes per row)           */
        /* rax  = k,  rsi = end = rowptr[i+1]                      */
        /* r11  = col[k]                                           */
        /* xmm0 = row sum,  xmm1 = temporary                       */

.Lrow:
        testq   %rdi, %rdi
        je      .Ldone                 /* no rows left: return */

        movq    (%rdx), %rax           /* k   = rowptr[i]   */
        movq    8(%rdx), %rsi          /* end = rowptr[i+1] (always in range) */
        vxorpd  %xmm0, %xmm0, %xmm0    /* sum = 0.0 */

.Linner:
        cmpq    %rsi, %rax             /* k < end ?   */
        jge     .Lrowend               /* (empty row naturally writes 0.0) */

        movq    (%rcx,%rax,8), %r11    /* r11    = col[k]               */
        vmovsd  (%r8,%rax,8), %xmm1    /* xmm1   = val[k]               */
        vmulsd  (%r9,%r11,8), %xmm1, %xmm1   /* xmm1 = val[k] * x[col[k]] */
        vaddsd  %xmm1, %xmm0, %xmm0    /* sum   += xmm1                 */
        incq    %rax                   /* k = k + 1                     */
        jmp     .Linner

.Lrowend:
        vmovsd  %xmm0, (%r10)          /* y[i] = sum */
        addq    $8, %rdx               /* advance &rowptr[i] */
        addq    $8, %r10               /* advance &y[i]      */
        decq    %rdi                   /* one fewer row      */
        jmp     .Lrow

.Ldone:
        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
