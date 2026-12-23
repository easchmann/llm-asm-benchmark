/* spmv: y = M x, with M an nrows x ncols sparse matrix in CSR format.
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64 calling convention:
 *   rdi = nrows
 *   rsi = ncols            (not needed by the CSR algorithm)
 *   rdx = rowptr
 *   rcx = col
 *   r8  = val
 *   r9  = x
 *   8(%rsp) = y            (7th argument, passed on the stack)
 *
 * Register use inside the function:
 *   rax = j (nonzero index), rbx = column index scratch,
 *   rsi = end of current row (rowptr[i+1]), r10 = y, r11 = i,
 *   xmm0 = row sum, xmm1 = product scratch.
 *
 * The accumulation is done strictly in row order with scalar SSE2
 * operations, so the results are bit-identical to the straightforward
 * C implementation.
 */
    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    pushq   %rbx                    # save callee-saved register
    movq    16(%rsp), %r10          # r10 = y (stack arg: 8(%rsp) before push)

    xorl    %r11d, %r11d            # i = 0
    testq   %rdi, %rdi
    jle     .Ldone                  # nrows <= 0: nothing to do

    .p2align 4
.Lrow_loop:
    movq    (%rdx,%r11,8), %rax     # j   = rowptr[i]
    movq    8(%rdx,%r11,8), %rsi    # end = rowptr[i+1]
    xorpd   %xmm0, %xmm0            # sum = 0.0
    cmpq    %rsi, %rax
    jge     .Lrow_store             # empty row: y[i] = 0.0

    .p2align 4
.Linner_loop:
    movq    (%rcx,%rax,8), %rbx     # c = col[j]
    movsd   (%r8,%rax,8), %xmm1     # v = val[j]
    mulsd   (%r9,%rbx,8), %xmm1     # v = val[j] * x[c]
    addsd   %xmm1, %xmm0            # sum += v
    addq    $1, %rax                # j++
    cmpq    %rsi, %rax
    jl      .Linner_loop            # while (j < end)

.Lrow_store:
    movsd   %xmm0, (%r10,%r11,8)    # y[i] = sum
    addq    $1, %r11                # i++
    cmpq    %rdi, %r11
    jl      .Lrow_loop              # while (i < nrows)

.Ldone:
    popq    %rbx                    # restore callee-saved register
    ret
    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
