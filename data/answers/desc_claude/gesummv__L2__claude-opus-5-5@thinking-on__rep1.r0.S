    .text
    .globl gesummv
    .type gesummv, @function
# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
# rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B,
# rcx = tmp (unused), r8 = x, r9 = y
gesummv:
    xorq    %r10, %r10              # i = 0
    movq    %rdi, %rcx
    andq    $-4, %rcx               # vector bound = n & ~3

.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2     # accA
    vxorpd  %ymm3, %ymm3, %ymm3     # accB
    xorq    %r11, %r11              # j = 0
    testq   %rcx, %rcx
    jz      .Lreduce

.Lvec:
    vmovupd (%r8,%r11,8), %ymm4
    vmulpd  (%rsi,%r11,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  (%rdx,%r11,8), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3
    addq    $4, %r11
    cmpq    %rcx, %r11
    jb      .Lvec

.Lreduce:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

.Lscalar:
    cmpq    %rdi, %r11
    jae     .Lstore
    vmovsd  (%r8,%r11,8), %xmm4
    vmulsd  (%rsi,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  (%rdx,%r11,8), %xmm4, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3
    incq    %r11
    jmp     .Lscalar

.Lstore:
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * (A x)_i
    vmulsd  %xmm1, %xmm3, %xmm3     # beta  * (B x)_i
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)

    leaq    (%rsi,%rdi,8), %rsi     # next row of A
    leaq    (%rdx,%rdi,8), %rdx     # next row of B
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow

    vzeroupper
    ret
    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
