    .text
    .globl axpy
    .type axpy, @function
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm0      # ymm0 = {a,a,a,a}
    xorq    %rax, %rax             # rax = index
    movq    %rdi, %r8
    andq    $-4, %r8               # r8 = n rounded down to multiple of 4

    cmpq    $4, %rdi
    jl      .Lscalar

.Lvec_loop:
    cmpq    %r8, %rax
    jge     .Lscalar

    vmovupd (%rsi,%rax,8), %ymm1   # x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm2   # y[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1    # a*x
    vaddpd  %ymm2, %ymm1, %ymm1    # a*x + y
    vmovupd %ymm1, (%rdx,%rax,8)

    addq    $4, %rax
    jmp     .Lvec_loop

.Lscalar:
    cmpq    %rdi, %rax
    jge     .Ldone

    vmovsd  (%rsi,%rax,8), %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)

    incq    %rax
    jmp     .Lscalar

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
