# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# y = M x, M in CSR format (rowptr/col/val), x dense, y output.
#
# System V register usage on entry:
#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x
#   8(%rsp) = y (seventh argument)
#
# Internal:
#   rdi = remaining row count
#   rdx = &rowptr[i]   (advanced by 8 per row)
#   r10 = &y[i]        (advanced by 8 per row)
#   rax = k (current nonzero index)
#   rsi = end index for the current row (rowptr[i+1])
#   r11 = col[k]
#   xmm0 = row accumulator, xmm1 = temp

    .text
    .globl spmv
    .type  spmv, @function
spmv:
    /* fetch the 7th argument (y) from the stack */
    movq    8(%rsp), %r10

.Lrow_loop:
    testq   %rdi, %rdi
    je      .Ldone

    /* k   = rowptr[i];  end = rowptr[i+1] */
    movq    (%rdx), %rax
    movq    8(%rdx), %rsi

    /* sum = 0.0 */
    vpxor   %xmm0, %xmm0, %xmm0

.Linner_loop:
    cmpq    %rsi, %rax
    jae     .Lstore

    /* r11 = col[k] */
    movq    (%rcx,%rax,8), %r11
    /* xmm1 = val[k] * x[col[k]] */
    vmovsd  (%r8,%rax,8), %xmm1
    vmulsd  (%r9,%r11,8), %xmm1, %xmm1
    /* sum += xmm1 */
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rax
    jmp     .Linner_loop

.Lstore:
    /* y[i] = sum (always written, even for empty rows, since sum = 0.0) */
    vmovsd  %xmm0, (%r10)

    addq    $8, %rdx
    addq    $8, %r10
    decq    %rdi
    jmp     .Lrow_loop

.Ldone:
    ret
    .size spmv, .-spmv
