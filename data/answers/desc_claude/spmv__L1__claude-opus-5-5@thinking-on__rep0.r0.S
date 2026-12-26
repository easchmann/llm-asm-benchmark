    .text
    .globl spmv
    .type spmv, @function
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
# rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
# r8 = val, r9 = x, 8(%rsp) = y
spmv:
    movq    8(%rsp), %r10          # y
    pushq   %rbx
    xorl    %r11d, %r11d           # i = 0
    movq    (%rdx), %rax           # k = rowptr[0]

.Lrow:
    movq    8(%rdx,%r11,8), %rsi   # end = rowptr[i+1]
    vxorpd  %ymm0, %ymm0, %ymm0    # accumulator

.Lvec:
    leaq    4(%rax), %rbx
    cmpq    %rsi, %rbx
    jg      .Lreduce
    vmovdqu (%rcx,%rax,8), %ymm1           # 4 column indices
    vpcmpeqd %ymm2, %ymm2, %ymm2           # full mask
    vxorpd  %ymm3, %ymm3, %ymm3
    vgatherqpd %ymm2, (%r9,%ymm1,8), %ymm3 # x[col[k..k+3]]
    vmulpd  (%r8,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    movq    %rbx, %rax
    jmp     .Lvec

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar:
    cmpq    %rsi, %rax
    jge     .Lstore
    movq    (%rcx,%rax,8), %rbx
    vmovsd  (%r9,%rbx,8), %xmm1
    vmulsd  (%r8,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Lscalar

.Lstore:
    vmovsd  %xmm0, (%r10,%r11,8)
    movq    %rsi, %rax             # k = rowptr[i+1]
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lrow

    vzeroupper
    popq    %rbx
    ret
    .size spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
