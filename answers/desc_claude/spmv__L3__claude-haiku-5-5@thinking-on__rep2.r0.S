/* void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64 ABI:
 *   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
 *   r8  = val,   r9  = x,      y on the stack (8(%rsp) at entry)
 *
 * Scalar SSE2 implementation. Each row is accumulated in order, starting
 * from 0.0, so the rounding matches a straightforward reference loop.
 */

    .text
    .globl  spmv
    .type   spmv, @function

spmv:
    push    %rbx
    push    %r12
    push    %r13

    /* After three pushes, y (entry 8(%rsp)) is at 32(%rsp). */
    mov     32(%rsp), %r10          /* r10 = y */

    xor     %eax, %eax              /* i = 0 */

.Lrow:
    cmp     %rdi, %rax              /* i < nrows ? */
    jge     .Ldone

    mov     (%rdx,%rax,8), %r11     /* k   = rowptr[i]   */
    mov     8(%rdx,%rax,8), %r12    /* end = rowptr[i+1] */

    xorpd   %xmm0, %xmm0            /* sum = 0.0 */

    cmp     %r12, %r11              /* empty row? */
    jge     .Lstore

.Lnz:
    mov     (%rcx,%r11,8), %r13     /* j = col[k] */
    movsd   (%r8,%r11,8), %xmm1     /* xmm1 = val[k] */
    mulsd   (%r9,%r13,8), %xmm1     /* xmm1 *= x[j] */
    addsd   %xmm1, %xmm0            /* sum += xmm1 */
    inc     %r11
    cmp     %r12, %r11
    jl      .Lnz

.Lstore:
    movsd   %xmm0, (%r10,%rax,8)    /* y[i] = sum */
    inc     %rax
    jmp     .Lrow

.Ldone:
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
