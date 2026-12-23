/* spmv - CSR sparse matrix-vector product
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * SysV AMD64: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x,
 *             y on stack at 8(%rsp).
 * Only caller-saved registers are used; no calls.
 */
    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    movq    8(%rsp), %r10           /* r10 = y (7th argument)          */

    /* rdi counts remaining rows (nrows >= 1, so fall straight in).
     * rdx points at rowptr[i], r10 points at y[i]. */
.Lrow:
    movq    (%rdx), %rax            /* rax = k = rowptr[i]             */
    movq    8(%rdx), %rsi           /* rsi = end = rowptr[i+1]         */
    xorpd   %xmm0, %xmm0            /* s = 0.0                         */

.Linner:
    cmpq    %rsi, %rax              /* while (k < end)                 */
    jge     .Lrow_done
    movq    (%rcx,%rax,8), %r11     /* r11 = col[k]                    */
    movsd   (%r9,%r11,8), %xmm1     /* xmm1 = x[col[k]]                */
    mulsd   (%r8,%rax,8), %xmm1     /* xmm1 = val[k] * x[col[k]]       */
    addsd   %xmm1, %xmm0            /* s += val[k] * x[col[k]]         */
    incq    %rax                    /* k++                             */
    jmp     .Linner

.Lrow_done:
    movsd   %xmm0, (%r10)           /* y[i] = s (always written)       */
    addq    $8, %rdx                /* advance to rowptr[i+1]          */
    addq    $8, %r10                /* advance to y[i+1]               */
    decq    %rdi
    jne     .Lrow

    ret
    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
