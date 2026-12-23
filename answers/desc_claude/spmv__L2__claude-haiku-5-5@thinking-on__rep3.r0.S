/* y = M x for an nrows x ncols matrix in CSR format.
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64: rdi=nrows, rsi=ncols (unused), rdx=rowptr, rcx=col,
 * r8=val, r9=x, y on the stack at 8(%rsp) on entry.
 */

    .text
    .globl spmv
    .type spmv, @function

spmv:
    movq    8(%rsp), %r10           /* r10 = y (7th argument) */
    pushq   %rbx                    /* rbx and r12 are callee-saved */
    pushq   %r12

    xorq    %r11, %r11              /* r11 = i = 0 */

.Lrow:
    cmpq    %rdi, %r11              /* if i >= nrows, done */
    jge     .Ldone

    movq    (%rdx,%r11,8), %rax     /* k   = rowptr[i]   */
    movq    8(%rdx,%r11,8), %r12    /* end = rowptr[i+1] */
    xorpd   %xmm0, %xmm0            /* sum = 0.0 */

    cmpq    %r12, %rax
    jge     .Lstore                 /* empty row */

.Lnz:
    movq    (%rcx,%rax,8), %rbx     /* j = col[k] */
    movsd   (%r8,%rax,8), %xmm1     /* v = val[k] */
    mulsd   (%r9,%rbx,8), %xmm1     /* v *= x[j] */
    addsd   %xmm1, %xmm0            /* sum += v */
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lnz

.Lstore:
    movsd   %xmm0, (%r10,%r11,8)    /* y[i] = sum */
    incq    %r11
    jmp     .Lrow

.Ldone:
    popq    %r12
    popq    %rbx
    ret

    .size spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
