# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
# SysV: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y

    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %rax
    andq    $-4, %rax              # n4 = n & ~3
    xorq    %r10, %r10             # i = 0

.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2    # acc A
    vxorpd  %ymm3, %ymm3, %ymm3    # acc B
    xorq    %r11, %r11             # j = 0

    cmpq    %rax, %r11
    jae     .Lreduce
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
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    vextractf128 $1, %ymm3, %xmm6
    vaddpd  %xmm6, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3

    cmpq    %rdi, %r11
    jae     .Lfinish
.Ltail:
    vmovsd  (%r8,%r11,8), %xmm4
    vmulsd  (%rsi,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  (%rdx,%r11,8), %xmm4, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3
    incq    %r11
    cmpq    %rdi, %r11
    jb      .Ltail

.Lfinish:
    vmovsd  %xmm2, (%rcx,%r10,8)   # tmp[i] = (A x)[i]
    vmulsd  %xmm0, %xmm2, %xmm2    # alpha * Ax
    vmulsd  %xmm1, %xmm3, %xmm3    # beta * Bx
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)    # y[i]

    leaq    (%rsi,%rdi,8), %rsi    # next row of A
    leaq    (%rdx,%rdi,8), %rdx    # next row of B
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow

    vzeroupper
.Ldone:
    ret
    .size gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
