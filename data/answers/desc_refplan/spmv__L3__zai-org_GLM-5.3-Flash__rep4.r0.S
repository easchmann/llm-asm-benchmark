# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR sparse matrix - dense vector product, scalar loop.

    .text
    .globl spmv
spmv:
    # System V args:
    #   rdi = nrows, rsi = ncols (unused), rdx = rowptr,
    #   rcx = col, r8 = val, r9 = x, y = 8(%rsp)
    movq    8(%rsp), %r10           # r10 = y

    movq    %rdi, %rdi              # rdi = remaining row count
    testq   %rdi, %rdi
    jz      .Ldone

.Lrow_loop:
    # k = rowptr[i]   (at rdx)
    # end = rowptr[i+1] (at rdx + 8)
    movq    (%rdx), %rax            # rax = k = rowptr[i]
    movq    8(%rdx), %rsi           # rsi = end = rowptr[i+1]

    vxorpd  %xmm0, %xmm0, %xmm0     # sum = 0.0

.Lnz_loop:
    cmpq    %rsi, %rax
    jge     .Lstore                 # while k < end

    movq    (%rcx,%rax,8), %r11     # r11 = col[k]
    vmulsd  (%r8,%rax,8), %xmm0, %xmm1   # xmm1 = val[k] * sum? no:
    # careful: need xmm1 = val[k] * x[col[k]], then add
    vmovsd  (%r8,%rax,8), %xmm1     # xmm1 = val[k]
    vmulsd  (%r9,%r11,8), %xmm1, %xmm1   # xmm1 = val[k] * x[col[k]]
    vaddsd  %xmm1, %xmm0, %xmm0     # sum += xmm1
    incq    %rax
    jmp     .Lnz_loop

.Lstore:
    vmovsd  %xmm0, (%r10)           # y[i] = sum
    addq    $8, %rdx                # advance rowptr pointer
    addq    $8, %r10                # advance y pointer
    decq    %rdi
    jnz     .Lrow_loop

.Ldone:
    ret
