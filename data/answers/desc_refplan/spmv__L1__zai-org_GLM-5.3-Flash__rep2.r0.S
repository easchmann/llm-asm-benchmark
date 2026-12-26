# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR sparse matrix-vector product, scalar (VEX-encoded) double arithmetic.
# GNU assembler, AT&T syntax, System V AMD64 ABI.
    .text
    .globl spmv
    .type  spmv, @function
spmv:
    # Registers on entry (System V):
    #   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
    #   r8  = val,   r9  = x,     8(%rsp) = y (7th argument)
    movq  8(%rsp), %r10          # r10 = y
    testq %rdi, %rdi
    je    .Ldone                 # nrows >= 1 per spec, but guard anyway

.Lrow_loop:
    movq  (%rdx), %rax           # rax = k = rowptr[i]
    movq  8(%rdx), %rsi          # rsi = end = rowptr[i+1]
    vpxor %xmm0, %xmm0, %xmm0    # xmm0 = sum = 0.0

.Linner_loop:
    cmpq  %rsi, %rax
    jae   .Lstore                # k >= end -> row finished
    movq  (%rcx,%rax,8), %r11    # r11 = col[k]
    vmovsd (%r9,%r11,8), %xmm1   # xmm1 = x[col[k]]
    vmulsd (%r8,%rax,8), %xmm1, %xmm1   # xmm1 = val[k] * x[col[k]]
    vaddsd %xmm1, %xmm0, %xmm0   # sum += ...
    incq  %rax
    jmp   .Linner_loop

.Lstore:
    vmovsd %xmm0, (%r10)         # y[i] = sum (0.0 for empty rows)
    addq  $8, %rdx               # advance to rowptr[i+1]
    addq  $8, %r10               # advance to y[i+1]
    decq  %rdi
    jne   .Lrow_loop

.Ldone:
    ret
    .size spmv, .-spmv
