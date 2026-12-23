# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
# SysV: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y

    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    movq    %rdi, %rax
    andq    $-4, %rax                # n rounded down to multiple of 4
    xorl    %r11d, %r11d             # i = 0

.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2      # acc A*x
    vxorpd  %ymm3, %ymm3, %ymm3      # acc B*x
    xorl    %r10d, %r10d             # j = 0
    testq   %rax, %rax
    jz      .Lvdone

.Lvec:
    vmovupd (%r8,%r10,8), %ymm4
    vmulpd  (%rsi,%r10,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  (%rdx,%r10,8), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3
    addq    $4, %r10
    cmpq    %rax, %r10
    jb      .Lvec

.Lvdone:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    cmpq    %rdi, %r10
    jae     .Ltdone

.Ltail:
    vmovsd  (%r8,%r10,8), %xmm4
    vmulsd  (%rsi,%r10,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  (%rdx,%r10,8), %xmm4, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Ltail

.Ltdone:
    vmovsd  %xmm2, (%rcx,%r11,8)     # tmp[i]
    vmulsd  %xmm0, %xmm2, %xmm2      # alpha*tmp
    vmulsd  %xmm1, %xmm3, %xmm3      # beta*y
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r11,8)      # y[i]

    leaq    (%rsi,%rdi,8), %rsi      # next row of A
    leaq    (%rdx,%rdi,8), %rdx      # next row of B
    incq    %r11
    cmpq    %rdi, %r11
    jb      .Lrow

    vzeroupper
    ret
    .size   gesummv, .-gesummv
