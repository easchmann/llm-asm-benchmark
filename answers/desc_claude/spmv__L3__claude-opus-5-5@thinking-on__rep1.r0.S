    .text
    .globl spmv
    .type spmv, @function
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
# rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x, 8(%rsp)=y
spmv:
    pushq   %rbx
    pushq   %r12
    movq    24(%rsp), %r10          # y
    xorq    %r11, %r11              # i = 0
    movq    (%rdx), %rax            # k = rowptr[0]

.Lrow:
    movq    8(%rdx,%r11,8), %rsi    # end = rowptr[i+1]
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator
    leaq    -4(%rsi), %r12          # end - 4
    cmpq    %r12, %rax
    jg      .Lreduce

.Lvec:
    vmovdqu (%rcx,%rax,8), %ymm1    # 4 column indices
    vpcmpeqd %ymm3, %ymm3, %ymm3    # full mask
    vxorpd  %ymm2, %ymm2, %ymm2
    vgatherqpd %ymm3, (%r9,%ymm1,8), %ymm2
    vmulpd  (%r8,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %r12, %rax
    jle     .Lvec

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    cmpq    %rsi, %rax
    jge     .Lstore
.Ltail:
    movq    (%rcx,%rax,8), %rbx
    vmovsd  (%r8,%rax,8), %xmm1
    vmulsd  (%r9,%rbx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Ltail

.Lstore:
    vmovsd  %xmm0, (%r10,%r11,8)
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lrow

    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
