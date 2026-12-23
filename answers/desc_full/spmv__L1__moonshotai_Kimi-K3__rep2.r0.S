/* spmv.S -- CSR sparse matrix-vector multiply: y = A*x
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64 calling convention:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8  = val,   r9  = x,     [rsp+8] = y  (7th argument on stack)
 *
 * Register use inside:
 *   rax = i (row index)        rdi = nrows
 *   rdx = rowptr               rcx = col
 *   r8  = val                  r9  = x
 *   r10 = y                    r11 = k (running nonzero index)
 *   rsi = end of current row (rowptr[i+1]); ncols is not needed
 *   rbx = temporary column index (callee-saved, so pushed/popped)
 *   xmm0 = running sum, xmm1 = product val[k]*x[col[k]]
 *
 * The running index k is carried from row to row because
 * rowptr[i+1] of one row equals rowptr[i] of the next.
 */
    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    movq    8(%rsp), %r10           /* r10 = y (load before push changes rsp) */
    pushq   %rbx
    movq    (%rdx), %r11            /* k = rowptr[0] */
    xorl    %eax, %eax              /* i = 0 */

    .p2align 4
.Lrow_loop:
    movq    8(%rdx,%rax,8), %rsi    /* end = rowptr[i+1] */
    xorpd   %xmm0, %xmm0            /* sum = 0.0 */
    cmpq    %rsi, %r11
    jge     .Lrow_done              /* empty row: k >= end */

    .p2align 4
.Linner_loop:
    movq    (%rcx,%r11,8), %rbx     /* rbx = col[k] */
    movsd   (%r8,%r11,8), %xmm1     /* xmm1 = val[k] */
    mulsd   (%r9,%rbx,8), %xmm1     /* xmm1 = val[k] * x[col[k]] */
    addsd   %xmm1, %xmm0            /* sum += val[k] * x[col[k]] */
    incq    %r11                    /* k++ */
    cmpq    %rsi, %r11
    jl      .Linner_loop            /* while (k < end) */

.Lrow_done:
    movsd   %xmm0, (%r10,%rax,8)    /* y[i] = sum */
    incq    %rax                    /* i++ */
    cmpq    %rdi, %rax
    jl      .Lrow_loop              /* while (i < nrows) */

    popq    %rbx
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
