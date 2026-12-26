    .text
    .globl axpy
    .type axpy, @function
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm1      # ymm1 = {a,a,a,a}

    xorq    %rcx, %rcx
    movq    %rdi, %rax
    andq    $-4, %rax              # rax = n rounded down to multiple of 4

    cmpq    %rax, %rcx
    jge     .Lrem

.Lvec:
    vmovupd (%rsi,%rcx,8), %ymm2    # x[i..i+3]
    vmovupd (%rdx,%rcx,8), %ymm3    # y[i..i+3]
    vmulpd  %ymm1, %ymm2, %ymm2     # a*x
    vaddpd  %ymm3, %ymm2, %ymm2     # a*x + y
    vmovupd %ymm2, (%rdx,%rcx,8)
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lvec

.Lrem:
    cmpq    %rdi, %rcx
    jge     .Ldone

.Lsloop:
    vmovsd  (%rsi,%rcx,8), %xmm2
    vmovsd  (%rdx,%rcx,8), %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lsloop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
