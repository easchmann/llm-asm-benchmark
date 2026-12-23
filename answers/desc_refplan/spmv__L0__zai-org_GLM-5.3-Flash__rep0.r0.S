# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR sparse matrix-vector product, scalar loop with VEX-encoded
# scalar double instructions (SSE2 semantics via AVX encoding).
#
# System V AMD64 arguments:
#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
#   r8  = val,   r9 = x,     8(%rsp) = y (7th argument)

    .text
    .globl spmv
    .type  spmv, @function
spmv:
    # fetch y (7th argument): return address at 0(%rsp), y at 8(%rsp)
    movq    8(%rsp), %r10

.Lrow_loop:
    testq   %rdi, %rdi              # any rows left?
    je      .Ldone

    # k = rowptr[i], end = rowptr[i+1]
    movq    (%rdx), %rax
    movq    8(%rdx), %rsi

    vxorpd  %xmm0, %xmm0, %xmm0     # s = 0.0
    cmpq    %rsi, %rax
    jae     .Lstore                 # empty row -> store 0.0

.Linner:
    movq    (%rcx,%rax,8), %r11                 # c = col[k]
    vmovsd  (%r8,%rax,8), %xmm1                 # v = val[k]
    vmulsd  (%r9,%r11,8), %xmm1, %xmm1          # v *= x[c]
    vaddsd  %xmm1, %xmm0, %xmm0                 # s += v
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Linner

.Lstore:
    vmovsd  %xmm0, (%r10)           # y[i] = s (always written)
    addq    $8, %rdx                # advance to rowptr[i+1]
    addq    $8, %r10                # advance to y[i+1]
    decq    %rdi
    jmp     .Lrow_loop

.Ldone:
    ret
    .size   spmv, .-spmv
