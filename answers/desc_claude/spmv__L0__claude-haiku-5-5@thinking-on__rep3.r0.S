/* void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64 ABI:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8  = val,   r9  = x,     y on stack at 8(%rsp) on entry.
 *
 * Register use:
 *   rdi  nrows
 *   rdx  rowptr
 *   rcx  col
 *   r8   val
 *   r9   x
 *   r10  y
 *   rax  i (row index)
 *   r11  k (nonzero index)
 *   r12  row end (rowptr[i+1])
 *   r13  column index col[k]
 *   xmm0 running sum s
 *   xmm1 scratch product
 *
 * r12 and r13 are callee-saved, so they are pushed and popped.
 * The summation order is sequential, matching the C reference.
 * No calls are made, so stack alignment does not matter.
 */

    .text
    .globl spmv
    .type  spmv, @function

spmv:
    movq    8(%rsp), %r10          /* y (7th argument) */
    push    %r12
    push    %r13

    xorq    %rax, %rax             /* i = 0 */

.Louter:
    cmpq    %rdi, %rax             /* while (i < nrows) */
    jge     .Ldone

    movq    (%rdx,%rax,8), %r11    /* k   = rowptr[i]   */
    movq    8(%rdx,%rax,8), %r12   /* end = rowptr[i+1] */
    xorpd   %xmm0, %xmm0           /* s = 0.0 */

    cmpq    %r12, %r11
    jge     .Lstore                /* empty row */

.Linner:
    movq    (%rcx,%r11,8), %r13    /* c = col[k] */
    movsd   (%r8,%r11,8), %xmm1    /* val[k] */
    mulsd   (%r9,%r13,8), %xmm1    /* val[k] * x[c] */
    addsd   %xmm1, %xmm0           /* s += product */
    incq    %r11
    cmpq    %r12, %r11
    jl      .Linner

.Lstore:
    movsd   %xmm0, (%r10,%rax,8)   /* y[i] = s */
    incq    %rax
    jmp     .Louter

.Ldone:
    pop     %r13
    pop     %r12
    ret

    .size spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
