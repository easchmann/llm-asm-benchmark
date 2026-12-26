# void axpy(long n, double a, const double *x, double *y)
# y[i] = a * x[i] + y[i] for i in [0, n)
#
# System V AMD64: n -> rdi, a -> xmm0, x -> rsi, y -> rdx
# Uses AVX (256-bit) for the main loop and AVX2 vbroadcastsd
# to splat the scalar. Only caller-saved registers are used.

    .text
    .globl axpy
    .type  axpy, @function
axpy:
    # rax = n & -4  : end index (exclusive) of the 4-way vector part
    movq    %rdi, %rax
    andq    $-4, %rax

    # ymm0 = a broadcast to all four lanes; its low lane is still a,
    # so ymm0's xmm0 view serves the scalar tail as well.
    # (vbroadcastsd reg,reg form is AVX2, which is permitted.)
    vbroadcastsd %xmm0, %ymm0

    # rcx = element index i
    xorl    %ecx, %ecx

.Lvector_loop:
    cmpq    %rax, %rcx              # while (i < n & -4)
    jae     .Lscalar_start

    vmovupd (%rsi,%rcx,8), %ymm1    # ymm1 = x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1     # ymm1 = a * x[i..i+3]
    vmovupd (%rdx,%rcx,8), %ymm2    # ymm2 = y[i..i+3]
    vaddpd  %ymm1, %ymm2, %ymm2     # ymm2 = a*x[i..i+3] + y[i..i+3]
    vmovupd %ymm2, (%rdx,%rcx,8)    # y[i..i+3] = ymm2

    addq    $4, %rcx
    jmp     .Lvector_loop

.Lscalar_start:
.Lscalar_loop:
    cmpq    %rdi, %rcx              # while (i < n)
    jae     .Ldone

    vmovsd  (%rsi,%rcx,8), %xmm1    # xmm1 = x[i]
    vmulsd  %xmm0, %xmm1, %xmm1     # xmm1 = a * x[i]
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1   # xmm1 += y[i]
    vmovsd  %xmm1, (%rdx,%rcx,8)    # y[i] = xmm1

    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size  axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
