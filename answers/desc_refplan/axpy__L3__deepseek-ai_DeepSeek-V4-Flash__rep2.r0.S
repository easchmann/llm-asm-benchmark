    .text
    .globl axpy
    .type axpy, @function
axpy:
    # rdi = n, rsi = x, rdx = y, xmm0 = a
    # Compute n & -4 (round down to multiple of 4) into rax
    movq    %rdi, %rax
    andq    $-4, %rax

    # Broadcast a into ymm0
    vbroadcastsd %xmm0, %ymm0

    xorq    %rcx, %rcx                 # i = 0

    # Vector loop: for (i = 0; i < rax; i += 4)
    cmpq    %rax, %rcx
    jge     .Lscalar_start

.Lvector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1       # load x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1        # ymm1 = a * x[i..i+3]
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1 # ymm1 += y[i..i+3]
    vmovupd %ymm1, (%rdx,%rcx,8)       # store back to y[i..i+3]

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lvector_loop

.Lscalar_start:
    # Scalar loop: for (; i < n; ++i)
    cmpq    %rdi, %rcx
    jge     .Ldone

.Lscalar_loop:
    movsd   (%rsi,%rcx,8), %xmm1       # load x[i]
    vmulsd  %xmm0, %xmm1, %xmm1        # xmm1 = a * x[i]
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1 # xmm1 += y[i]
    vmovsd  %xmm1, (%rdx,%rcx,8)       # store back to y[i]

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy
