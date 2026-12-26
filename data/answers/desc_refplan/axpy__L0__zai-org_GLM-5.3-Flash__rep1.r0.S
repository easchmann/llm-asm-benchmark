# void axpy(long n, double a, const double *x, double *y)
# y[i] = a * x[i] + y[i]
# System V AMD64: n in rdi, a in xmm0, x in rsi, y in rdx

    .text
    .globl axpy
    .type  axpy, @function
axpy:
    # rax = n & -4  (end index of the vector part)
    movq   %rdi, %rax
    andq   $-4, %rax

    # ymm0 = {a, a, a, a}
    vbroadcastsd %xmm0, %ymm0

    # rcx = i = 0
    xorq   %rcx, %rcx
    testq  %rax, %rax
    je     .Lscalar

.Lvector_loop:
    # ymm1 = a * x[i..i+3]
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    # ymm1 += y[i..i+3]; store to y[i..i+3]
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rcx,8)

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jb      .Lvector_loop

.Lscalar:
    cmpq    %rdi, %rcx
    jae     .Ldone

.Lscalar_loop:
    # y[i] = a * x[i] + y[i]
    vmulsd  (%rsi,%rcx,8), %xmm0, %xmm1
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rcx,8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
