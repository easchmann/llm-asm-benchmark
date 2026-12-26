# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# rdi = n, xmm0 = alpha, xmm1 = beta
# rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    testq   %rdi, %rdi
    jle     .Lret

    movq    %rdi, %rax
    andq    $-4, %rax               # n rounded down to multiple of 4
    xorq    %r10, %r10              # i = 0

.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2     # accA
    vxorpd  %ymm3, %ymm3, %ymm3     # accB
    xorq    %r11, %r11              # j = 0
    testq   %rax, %rax
    jz      .Lreduce

.Lvec:
    vmovupd (%r8,%r11,8), %ymm4
    vmulpd  (%rsi,%r11,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  (%rdx,%r11,8), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3
    addq    $4, %r11
    cmpq    %rax, %r11
    jb      .Lvec

.Lreduce:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3

.Ltail:
    cmpq    %rdi, %r11
    jae     .Ldone
    vmovsd  (%r8,%r11,8), %xmm4
    vmulsd  (%rsi,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  (%rdx,%r11,8), %xmm4, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3
    incq    %r11
    jmp     .Ltail

.Ldone:
    vmovsd  %xmm2, (%rcx,%r10,8)    # tmp[i]
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * tmp[i]
    vmulsd  %xmm1, %xmm3, %xmm3     # beta * y[i]
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)     # y[i]

    leaq    (%rsi,%rdi,8), %rsi     # next row of A
    leaq    (%rdx,%rdi,8), %rdx     # next row of B
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow

    vzeroupper
.Lret:
    ret
    .size   gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
