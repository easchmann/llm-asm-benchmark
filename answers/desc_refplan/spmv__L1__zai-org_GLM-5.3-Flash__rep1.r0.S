# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR sparse matrix-vector product, scalar loop (irregular column indices).
# System V AMD64: nrows=rdi, ncols=rsi, rowptr=rdx, col=rcx, val=r8, x=r9,
#                 y = first stack argument at 8(%rsp).

    .text
    .globl spmv
    .type  spmv, @function
spmv:
    # y is the 7th argument: on the stack (return address at 0(%rsp))
    mov    8(%rsp), %r10

.Lrow_loop:
    test   %rdi, %rdi
    je     .Ldone

    # k = rowptr[i], end = rowptr[i+1]
    mov    (%rdx), %rax
    mov    8(%rdx), %rsi

    # sum = 0.0
    vxorpd %xmm0, %xmm0, %xmm0

    # skip inner loop for empty rows
    cmp    %rsi, %rax
    jae    .Lstore

.Linner_loop:
    # r11 = col[k]
    mov    (%rcx,%rax,8), %r11
    # xmm1 = val[k]
    vmovsd (%r8,%rax,8), %xmm1
    # xmm1 = val[k] * x[col[k]]
    vmulsd (%r9,%r11,8), %xmm1, %xmm1
    # sum += xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    # k++
    add    $1, %rax
    cmp    %rsi, %rax
    jb     .Linner_loop

.Lstore:
    # y[i] = sum
    vmovsd %xmm0, (%r10)

    # advance to next row
    add    $8, %rdx
    add    $8, %r10
    sub    $1, %rdi
    jmp    .Lrow_loop

.Ldone:
    ret
    .size spmv, .-spmv
