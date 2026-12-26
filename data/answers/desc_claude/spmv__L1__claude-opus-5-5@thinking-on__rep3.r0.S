    .text
    .globl  spmv
    .type   spmv, @function
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
# rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x, 8(%rsp) = y
spmv:
    movq    %rdi, -8(%rsp)          # save nrows in red zone (leaf function)
    movq    8(%rsp), %r10           # y
    xorq    %r11, %r11              # i = 0
    movq    (%rdx), %rax            # k = rowptr[0]

.Lrow:
    movq    8(%rdx,%r11,8), %rsi    # end = rowptr[i+1]
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator
    subq    $3, %rsi                # end - 3
    cmpq    %rsi, %rax
    jge     .Lreduce

.Lvec:
    vmovdqu (%rcx,%rax,8), %ymm1            # 4 column indices
    vpcmpeqd %ymm2, %ymm2, %ymm2            # all-ones mask
    vxorpd  %ymm3, %ymm3, %ymm3
    vgatherqpd %ymm2, (%r9,%ymm1,8), %ymm3  # x[col[k..k+3]]
    vmulpd  (%r8,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %rsi, %rax
    jl      .Lvec

.Lreduce:
    addq    $3, %rsi                # restore end
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    cmpq    %rsi, %rax
    jge     .Lstore
.Ltail:
    movq    (%rcx,%rax,8), %rdi     # column index
    vmovsd  (%r8,%rax,8), %xmm1
    vmulsd  (%r9,%rdi,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Ltail

.Lstore:
    vmovsd  %xmm0, (%r10,%r11,8)    # y[i] = sum
    incq    %r11
    cmpq    -8(%rsp), %r11
    jl      .Lrow

    vzeroupper
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
