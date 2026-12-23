# void scal(long n, double a, double *x)
# rdi = n, xmm0 = a, rsi = x

    .globl scal
    .text
scal:
    testq   %rdi, %rdi
    jle     .Ldone

    vmovddup %xmm0, %xmm0        # xmm0 = [a, a]
    vmovapd  %xmm0, %xmm1
    vinsertf128 $1, %xmm0, %ymm1, %ymm1  # ymm1 = [a,a,a,a]

    movq    %rdi, %rcx
    xorq    %rax, %rax

    cmpq    $4, %rcx
    jl      .Ltail_setup

    movq    %rcx, %rdx
    andq    $-4, %rdx            # number of elements processed in groups of 4

.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rax,8)
    addq    $4, %rax
    cmpq    %rdx, %rax
    jl      .Lloop4

.Ltail_setup:
    cmpq    %rcx, %rax
    jge     .Ldone

.Ltail_loop:
    vmovsd  (%rsi,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%rax,8)
    incq    %rax
    cmpq    %rcx, %rax
    jl      .Ltail_loop

.Ldone:
    vzeroupper
    ret
