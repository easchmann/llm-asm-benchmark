    .text
    .globl axpy
    .type axpy, @function

axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm0      # broadcast a into all 4 lanes (xmm0 low lane unchanged)

    movq    %rdi, %rcx             # rcx = remaining count
    xorq    %rax, %rax             # rax = index

.Lvec_loop:
    cmpq    $4, %rcx
    jl      .Lscalar_loop

    vmovupd (%rsi,%rax,8), %ymm1   # load 4 doubles from x
    vmovupd (%rdx,%rax,8), %ymm2   # load 4 doubles from y
    vmulpd  %ymm0, %ymm1, %ymm1    # x * a
    vaddpd  %ymm2, %ymm1, %ymm1    # + y
    vmovupd %ymm1, (%rdx,%rax,8)   # store to y

    addq    $4, %rax
    subq    $4, %rcx
    jmp     .Lvec_loop

.Lscalar_loop:
    testq   %rcx, %rcx
    jz      .Ldone

    vmovsd  (%rsi,%rax,8), %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)

    incq    %rax
    decq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
