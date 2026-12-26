# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR sparse matrix-vector product: y = M x
#
# System V AMD64 calling convention:
#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
#   r8  = val,   r9  = x,     8(%rsp) = y   (7th argument)
#
# Only caller-saved registers are used; no callee-saved state touched.

    .text
    .globl spmv
spmv:
    movq    8(%rsp), %r10        # r10 = y (points at y[i])

.Lrow_loop:
    testq   %rdi, %rdi           # rows remaining?
    je      .Ldone

    movq    (%rdx), %rax         # rax = k = rowptr[i]
    movq    8(%rdx), %rsi        # rsi = end = rowptr[i+1]
    vxorpd  %xmm0, %xmm0, %xmm0  # sum = 0.0

.Linner_loop:
    cmpq    %rsi, %rax           # k < end ?
    jae     .Lstore
    movq    (%rcx,%rax,8), %r11      # r11 = col[k]
    vmovapd %xmm0, %xmm1             # xmm1 = sum (preserve running sum)
    vmulsd  (%r8,%rax,8), %xmm1, %xmm1  # xmm1 = sum * val[k]
    vaddsd  (%r9,%r11,8), %xmm1, %xmm0  # xmm0 = sum * val[k] + x[col[k]]
    incq    %rax                      # k++
    jmp     .Linner_loop

.Lstore:
    vmovsd  %xmm0, (%r10)        # y[i] = sum (0.0 for empty rows)
    addq    $8, %rdx             # advance rowptr pointer
    addq    $8, %r10             # advance y pointer
    decq    %rdi                 # one less row
    jmp     .Lrow_loop

.Ldone:
    ret
