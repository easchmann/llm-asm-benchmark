# void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
# y = M x, CSR matrix-vector product.
# System V: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x,
# y (7th argument) is on the stack at 8(%rsp) on entry.
.text
.globl spmv
.type spmv, @function
spmv:
    movq    8(%rsp), %r10       # r10 = y

    # rdi = remaining rows
    # rdx points at rowptr[i]
    # r10 points at y[i]
.Lrow_loop:
    testq   %rdi, %rdi
    je      .Ldone

    # k = rowptr[i]; end = rowptr[i+1]
    movq    (%rdx), %rax        # rax = k
    movq    8(%rdx), %rsi       # rsi = end = rowptr[i+1]

    # sum = 0.0
    vpxor   %xmm0, %xmm0, %xmm0

.Lk_loop:
    cmpq    %rsi, %rax
    jae     .Lstore

    # r11 = col[k]
    movq    (%rcx,%rax,8), %r11
    # tmp = x[col[k]]
    vmovsd  (%r9,%r11,8), %xmm1
    # tmp *= val[k]
    vmulsd  (%r8,%rax,8), %xmm1, %xmm1
    # sum += tmp
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rax
    jmp     .Lk_loop

.Lstore:
    vmovsd  %xmm0, (%r10)       # y[i] = sum

    addq    $8, %rdx            # advance to rowptr[i+1]
    addq    $8, %r10            # advance to y[i+1]
    decq    %rdi
    jne     .Lrow_loop

.Ldone:
    ret
.size spmv, .-spmv
.section .note.GNU-stack,"",@progbits
