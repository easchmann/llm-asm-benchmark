# void axpy(long n, double a, const double *x, double *y)
# y[i] = a * x[i] + y[i]
# System V AMD64: n in rdi, a in xmm0, x in rsi, y in rdx.
# Assembled with GNU as, AT&T syntax. Uses AVX (256-bit), no AVX-512, no FMA.

    .text
    .globl  axpy
    .type   axpy, @function
axpy:
    # rax = n & -4  (end index of the vector part)
    movq    %rdi, %rax
    andq    $-4, %rax

    # ymm0 = a broadcast to all four lanes
    # (low lane of xmm0 still holds a for the scalar tail)
    vbroadcastsd %xmm0, %ymm0

    xorl    %ecx, %ecx          # i = 0

    .p2align 4
.Lvec_loop:
    cmpq    %rax, %rcx
    jae     .Lscalar            # i >= n4 -> scalar tail
    vmovupd (%rsi,%rcx,8), %ymm1        # x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1         # a * x[i..i+3]
    vmovupd (%rdx,%rcx,8), %ymm2        # y[i..i+3]
    vaddpd  %ymm1, %ymm2, %ymm2         # a*x + y
    vmovupd %ymm2, (%rdx,%rcx,8)        # store back to y
    addq    $4, %rcx
    jmp     .Lvec_loop

    .p2align 4
.Lscalar:
    cmpq    %rdi, %rcx
    jae     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1        # x[i]
    vmulsd  %xmm0, %xmm1, %xmm1         # a * x[i]
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1 # a*x[i] + y[i]
    vmovsd  %xmm1, (%rdx,%rcx,8)        # store back to y
    incq    %rcx
    jmp     .Lscalar

.Ldone:
    vzeroupper
    ret
    .size   axpy, .-axpy
