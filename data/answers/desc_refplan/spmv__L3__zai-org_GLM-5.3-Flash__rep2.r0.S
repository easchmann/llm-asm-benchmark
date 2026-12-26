# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR sparse matrix-vector product.  Scalar outer/inner loops with
# VEX-encoded scalar double-precision arithmetic.
#
# System V registers on entry:
#   rdi = nrows   rsi = ncols   rdx = rowptr   rcx = col
#   r8  = val     r9  = x       stack 8(%rsp) = y (7th argument)

    .text
    .globl spmv
spmv:
    mov    8(%rsp), %r10          # r10 = y

.Lrow_loop:
    test   %rdi, %rdi
    je     .Ldone

    mov    (%rdx), %rax           # rax = k = rowptr[i]
    mov    8(%rdx), %rsi          # rsi = end = rowptr[i+1]
    vxorpd %xmm0, %xmm0, %xmm0    # xmm0 = row sum = 0.0

.Linner_loop:
    cmp    %rsi, %rax
    jge    .Lstore
    mov    (%rcx,%rax,8), %r11    # r11 = col[k]
    vmovsd (%r8,%rax,8), %xmm1    # xmm1 = val[k]
    vmulsd (%r9,%r11,8), %xmm1, %xmm1   # xmm1 = val[k] * x[col[k]]
    vaddsd %xmm1, %xmm0, %xmm0    # sum += product
    inc    %rax
    jmp    .Linner_loop

.Lstore:
    vmovsd %xmm0, (%r10)          # y[i] = sum (also 0.0 for empty rows)
    add    $8, %rdx               # advance rowptr pointer
    add    $8, %r10               # advance y pointer
    dec    %rdi
    jmp    .Lrow_loop

.Ldone:
    ret
