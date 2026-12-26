# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR sparse matrix-vector product. Scalar loop over nonzeros, sequential
# summation in k order.

    .text
    .globl  spmv
    .type   spmv, @function

# Register usage (System V):
#   rdi = nrows (loop counter, remaining rows)
#   rsi = ncols (unused)
#   rdx = rowptr (advances 8 bytes per row)
#   rcx = col
#   r8  = val
#   r9  = x
#   r10 = y (loaded from stack; advances 8 bytes per row)
#   rax = k (current nonzero index)
#   r11 = col[k]
#   xmm0 = row sum, xmm1 = temporary product

spmv:
    movq    8(%rsp), %r10           # y is the 7th argument, on the stack

.Lrow_loop:
    testq   %rdi, %rdi              # any rows left?
    je      .Ldone

    movq    (%rdx), %rax            # k = rowptr[i]
    movq    8(%rdx), %rsi           # end = rowptr[i+1] (valid: nrows >= 1)
    vxorpd  %xmm0, %xmm0, %xmm0     # sum = 0.0

    cmpq    %rsi, %rax              # empty row? (k >= end)
    jae     .Lstore

.Linner:
    movq    (%rcx,%rax,8), %r11     # r11 = col[k]
    vmovsd  (%r8,%rax,8), %xmm1     # xmm1 = val[k]
    vmulsd  (%r9,%r11,8), %xmm1, %xmm1  # xmm1 = val[k] * x[col[k]]
    vaddsd  %xmm1, %xmm0, %xmm0     # sum += xmm1
    addq    $1, %rax
    cmpq    %rsi, %rax
    jb      .Linner

.Lstore:
    vmovsd  %xmm0, (%r10)           # y[i] = sum (always written, even for empty rows)
    addq    $8, %rdx                # advance rowptr to rowptr[i+1]
    addq    $8, %r10                # advance y to y[i+1]
    decq    %rdi
    jmp     .Lrow_loop

.Ldone:
    ret

    .size   spmv, .-spmv
