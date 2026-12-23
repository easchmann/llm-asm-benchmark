    .text
    .globl axpy
    .type axpy, @function
axpy:
    # rdi : long n
    # xmm0: double a
    # rsi : const double *x
    # rdx : double *y

    # Broadcast a across all 4 lanes of ymm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0
    vshufpd     $0,   %ymm0, %ymm0, %ymm0

    xorq    %rcx, %rcx

    # Vector loop if n >= 4
    cmpq    $4, %rdi
    jl      .Lscalar

.Lvec:
    vmovupd (%rsi, %rcx, 8), %ymm1
    vmovupd (%rdx, %rcx, 8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx, %rcx, 8)

    addq    $4, %rcx
    movq    %rdi, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jge     .Lvec

    vzeroupper

.Lscalar:
    cmpq    %rcx, %rdi
    jle     .Ldone

.Lscalar_loop:
    vmovsd  (%rsi, %rcx, 8), %xmm1
    vmovsd  (%rdx, %rcx, 8), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx, %rcx, 8)

    addq    $1, %rcx
    cmpq    %rcx, %rdi
    jg      .Lscalar_loop

.Ldone:
    ret
    .size axpy, .-axpy
