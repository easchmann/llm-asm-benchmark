# spmv: sparse matrix-vector multiply (CSR format).
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)

    .text
    .globl spmv
spmv:
    # System V calling convention:
    #   rdi = nrows
    #   rsi = ncols  (unused)
    #   rdx = rowptr
    #   rcx = col
    #   r8  = val
    #   r9  = x
    #   y is the 7th argument, at 8(%rsp) on entry (after return address)
    movq    8(%rsp), %r10        # r10 = y

    testq   %rdi, %rdi
    je      .Ldone               # nrows >= 1 per spec, but guard anyway

.Lrowloop:
    movq    0(%rdx), %rax        # rax = rowptr[i]   (start of row)
    movq    8(%rdx), %rsi        # rsi = rowptr[i+1] (end of row)

    vxorpd  %xmm0, %xmm0, %xmm0  # sum = 0.0

.Lnnzloop:
    cmpq    %rsi, %rax
    jae     .Lrowdone

    movq    (%rcx,%rax,8), %r11  # r11 = col[k]
    vmovsd  (%r9,%r11,8), %xmm1  # xmm1 = x[col[k]]
    vmulsd  (%r8,%rax,8), %xmm1, %xmm1  # xmm1 = val[k] * x[col[k]]
    vaddsd  %xmm1, %xmm0, %xmm0  # sum += product
    incq    %rax
    jmp     .Lnnzloop

.Lrowdone:
    vmovsd  %xmm0, (%r10)        # y[i] = sum

    addq    $8, %rdx
    addq    $8, %r10
    decq    %rdi
    jne     .Lrowloop

.Ldone:
    ret
