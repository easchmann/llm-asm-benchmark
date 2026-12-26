/* void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64 ABI:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8  = val,   r9  = x,     [rsp+8] = y  (7th arg on stack)
 *
 * y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
 */
    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    movq    8(%rsp), %r10           /* r10 = y (before push moves rsp) */
    pushq   %rbx                    /* save callee-saved rbx            */
    xorl    %eax, %eax              /* i = 0                            */
    testq   %rdi, %rdi
    jle     .Ldone                  /* nothing to do if nrows <= 0      */

.Lrow_loop:
    movq    (%rdx,%rax,8), %r11     /* k   = rowptr[i]                  */
    movq    8(%rdx,%rax,8), %rsi    /* end = rowptr[i+1] (ncols unused) */
    xorpd   %xmm0, %xmm0            /* sum = 0.0                        */
    cmpq    %rsi, %r11
    jge     .Lstore                 /* empty row -> y[i] = 0            */

.Linner:
    movq    (%rcx,%r11,8), %rbx     /* rbx = col[k]                     */
    movsd   (%r9,%rbx,8), %xmm1     /* xmm1 = x[col[k]]                 */
    mulsd   (%r8,%r11,8), %xmm1     /* xmm1 = val[k] * x[col[k]]        */
    addsd   %xmm1, %xmm0            /* sum += xmm1 (in-order, as in C)  */
    incq    %r11
    cmpq    %rsi, %r11
    jl      .Linner

.Lstore:
    movsd   %xmm0, (%r10,%rax,8)    /* y[i] = sum                       */
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lrow_loop

.Ldone:
    popq    %rbx
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
