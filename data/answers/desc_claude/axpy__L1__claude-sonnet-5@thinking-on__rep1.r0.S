    .text
    .globl axpy
    .type axpy, @function
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y

    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm0      # ymm0 = {a,a,a,a}

    xorq    %rcx, %rcx
    movq    %rdi, %r8
    andq    $-4, %r8               # r8 = n rounded down to multiple of 4

    cmpq    %r8, %rcx
    jge     .Lremainder

.Lvec_loop:
    vmovupd (%rsi,%rcx,8), %ymm1   # x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1    # a * x[i..i+3]
    vmovupd (%rdx,%rcx,8), %ymm2   # y[i..i+3]
    vaddpd  %ymm2, %ymm1, %ymm1    # a*x + y
    vmovupd %ymm1, (%rdx,%rcx,8)   # store back to y

    addq    $4, %rcx
    cmpq    %r8, %rcx
    jl      .Lvec_loop

.Lremainder:
    cmpq    %rdi, %rcx
    jge     .Ldone

.Lscalar_loop:
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%rdx,%rcx,8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rcx,8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
