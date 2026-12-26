    .text
    .globl gesummv
    .type gesummv, @function
# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
# rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B,
# rcx = tmp, r8 = x, r9 = y
gesummv:
    xorq    %rax, %rax              # i = 0
    movq    %rdi, %r11
    andq    $-4, %r11               # n rounded down to multiple of 4

.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2     # acc A
    vxorpd  %ymm3, %ymm3, %ymm3     # acc B
    xorq    %r10, %r10              # j = 0
    cmpq    %r11, %r10
    jge     .Lreduce

.Lvec:
    vmovupd (%r8,%r10,8), %ymm4
    vmulpd  (%rsi,%r10,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  (%rdx,%r10,8), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3
    addq    $4, %r10
    cmpq    %r11, %r10
    jl      .Lvec

.Lreduce:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

.Ltail:
    cmpq    %rdi, %r10
    jge     .Lstore
    vmovsd  (%r8,%r10,8), %xmm4
    vmulsd  (%rsi,%r10,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  (%rdx,%r10,8), %xmm4, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3
    incq    %r10
    jmp     .Ltail

.Lstore:
    vmovsd  %xmm2, (%rcx,%rax,8)    # tmp[i] = (A x)[i]
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * tmp[i]
    vmulsd  %xmm1, %xmm3, %xmm3     # beta * (B x)[i]
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%rax,8)     # y[i]

    leaq    (%rsi,%rdi,8), %rsi     # next row of A
    leaq    (%rdx,%rdi,8), %rdx     # next row of B
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lrow

    vzeroupper
    ret
    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
