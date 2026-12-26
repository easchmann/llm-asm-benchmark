# spmv: y = M*x, M in CSR format.
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V x86-64:
#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x
#   8(%rsp) = y  (7th argument on the stack)
#
# Uses SSE2/AVX/AVX2 (no AVX-512), no calls.

    .text
    .globl spmv
    .p2align 4

spmv:
    pushq %rbx
    pushq %r12

    movq  24(%rsp), %r10            # r10 = y
    movq  %rcx,     %rbx            # rbx = col base pointer
    movq  (%rdx),   %r12            # r12 = start index of current row = rowptr[0]
    vpcmpeqq %ymm7, %ymm7, %ymm7    # ymm7 = all-ones mask for vgatherqpd

.Louter:
    # rdx points at &rowptr[i]
    movq  8(%rdx), %rsi             # end index = rowptr[i+1]
    addq  $8,      %rdx             # advance to &rowptr[i+1]
    subq  %r12,    %rsi             # rsi = number of nonzeros in this row

    leaq  (%r8,%r12,8), %rax        # rax = val pointer for this row
    leaq  (%rbx,%r12,8), %rcx       # rcx = col pointer for this row

    vxorpd %ymm1, %ymm1, %ymm1      # vector accumulator
    vxorpd %xmm4, %xmm4, %xmm4      # scalar accumulator (tail)

    cmpq  $4, %rsi
    jb    .Ltail

.Linner:
    vmovupd (%rax), %ymm2           # 4 values
    vmovupd (%rcx), %ymm3           # 4 column indices (qwords)
    vgatherqpd %ymm7, (%r9,%ymm3,8), %ymm4   # xmm8-free gather: x[col[k]] with mask ymm7
    vmulpd  %ymm4, %ymm2, %ymm2     # val[k] * x[col[k]]
    vaddpd  %ymm2, %ymm1, %ymm1     # accumulate
    addq  $32, %rax
    addq  $32, %rcx
    subq  $4,  %rsi
    cmpq  $4,  %rsi
    jae   .Linner

.Ltail:
    testq %rsi, %rsi
    jz    .Lhsum
.Ltailloop:
    vmovsd (%rax), %xmm5            # val[k]
    movq   (%rcx), %r11             # col[k]
    vmulsd (%r9,%r11,8), %xmm5, %xmm5   # * x[col[k]]
    vaddsd %xmm5, %xmm4, %xmm4
    addq  $8, %rax
    addq  $8, %rcx
    subq  $1, %rsi
    jnz   .Ltailloop

.Lhsum:
    # horizontal sum of ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm3     # [a0+a2, a1+a3]
    vunpckhpd %xmm3, %xmm3, %xmm2   # [a1+a3, a1+a3]
    vaddsd  %xmm2, %xmm3, %xmm3     # total in xmm3 (low lane)
    vaddsd  %xmm4, %xmm3, %xmm3     # add scalar tail accumulator

    vmovsd %xmm3, (%r10)            # store result of this row
    addq  $8, %r10
    movq  (%rdx), %r12              # start index of next row = rowptr[i+1]
    subq  $1, %rdi
    jnz   .Louter

    vzeroupper
    popq  %r12
    popq  %rbx
    ret
