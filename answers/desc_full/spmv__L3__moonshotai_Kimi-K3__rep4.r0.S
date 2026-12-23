/* spmv — CSR sparse matrix * dense vector
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64 arguments:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8  = val,   r9  = x,     [rsp+8] = y   (7th arg on stack)
 *
 * Accumulation is done strictly in column order within each row so the
 * floating-point result matches the naive sequential C implementation.
 */
    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    movq    8(%rsp), %r10           # r10 = y (stack argument, load before push)
    pushq   %rbx                    # save callee-saved temp register
    xorl    %r11d, %r11d            # i = 0

.Lrow_loop:
    movq    (%rdx,%r11,8), %rax     # j   = rowptr[i]
    movq    8(%rdx,%r11,8), %rsi    # end = rowptr[i+1]
    xorpd   %xmm0, %xmm0            # sum = 0.0
    cmpq    %rsi, %rax
    jae     .Lstore                 # empty row?

.Linner_loop:
    movq    (%rcx,%rax,8), %rbx     # c = col[j]
    movsd   (%r8,%rax,8), %xmm1     # v = val[j]
    mulsd   (%r9,%rbx,8), %xmm1     # v *= x[c]
    addsd   %xmm1, %xmm0            # sum += v
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Linner_loop

.Lstore:
    movsd   %xmm0, (%r10,%r11,8)    # y[i] = sum
    incq    %r11
    cmpq    %rdi, %r11
    jb      .Lrow_loop

    popq    %rbx
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
