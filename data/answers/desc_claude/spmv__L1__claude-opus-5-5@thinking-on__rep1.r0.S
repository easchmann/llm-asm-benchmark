    .text
    .globl  spmv
    .type   spmv, @function
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
# rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
# r8 = val, r9 = x, 8(%rsp) = y
spmv:
    pushq   %rbx
    movq    16(%rsp), %r10          # y
    xorq    %r11, %r11              # i = 0

.Lrow:
    movq    (%rdx,%r11,8), %rax     # k   = rowptr[i]
    movq    8(%rdx,%r11,8), %rsi    # end = rowptr[i+1]
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator

.Lvec:
    leaq    4(%rax), %rbx
    cmpq    %rsi, %rbx
    jg      .Lreduce
    vmovdqu (%rcx,%rax,8), %ymm2            # 4 column indices
    vpcmpeqd %ymm3, %ymm3, %ymm3            # mask = all ones
    vxorpd  %ymm4, %ymm4, %ymm4
    vgatherqpd %ymm3, (%r9,%ymm2,8), %ymm4  # x[col[k..k+3]]
    vmulpd  (%r8,%rax,8), %ymm4, %ymm4      # * val[k..k+3]
    vaddpd  %ymm4, %ymm0, %ymm0
    movq    %rbx, %rax
    jmp     .Lvec

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ltail:
    cmpq    %rsi, %rax
    jge     .Lstore
    movq    (%rcx,%rax,8), %rbx
    vmovsd  (%r9,%rbx,8), %xmm1
    vmulsd  (%r8,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Ltail

.Lstore:
    vmovsd  %xmm0, (%r10,%r11,8)
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lrow

    vzeroupper
    popq    %rbx
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
