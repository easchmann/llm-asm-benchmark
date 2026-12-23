    .text
    .globl gesummv
    .type gesummv, @function
# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
# rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B, rcx = tmp,
# r8 = x, r9 = y
gesummv:
    movq    %rdi, %r11
    andq    $-4, %r11              # r11 = n rounded down to multiple of 4
    xorl    %ecx, %ecx             # i = 0 (tmp not needed)

.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2    # acc for A*x
    vxorpd  %ymm3, %ymm3, %ymm3    # acc for B*x
    xorl    %eax, %eax             # j = 0
    testq   %r11, %r11
    jz      .Lreduce

.Lvec:
    vmovupd (%r8,%rax,8), %ymm4
    vmulpd  (%rsi,%rax,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  (%rdx,%rax,8), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3
    addq    $4, %rax
    cmpq    %r11, %rax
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

    cmpq    %rdi, %rax
    jae     .Ldone

.Lscalar:
    vmovsd  (%r8,%rax,8), %xmm4
    vmulsd  (%rsi,%rax,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  (%rdx,%rax,8), %xmm4, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lscalar

.Ldone:
    vmulsd  %xmm0, %xmm2, %xmm2    # alpha * tmp
    vmulsd  %xmm1, %xmm3, %xmm3    # beta * y
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%rcx,8)

    leaq    (%rsi,%rdi,8), %rsi    # next row of A
    leaq    (%rdx,%rdi,8), %rdx    # next row of B
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lrow

    vzeroupper
    ret
    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
