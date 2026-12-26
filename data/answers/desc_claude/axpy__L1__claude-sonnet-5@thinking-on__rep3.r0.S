    .text
    .globl axpy
    .type axpy, @function

axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm0     # broadcast a into all 4 lanes

    xorq    %rcx, %rcx
    movq    %rdi, %rax
    andq    $-4, %rax             # largest multiple of 4 <= n

.Lvec_loop:
    cmpq    %rax, %rcx
    jge     .Lscalar_loop

    vmovupd (%rsi,%rcx,8), %ymm1  # load x[i..i+3]
    vmovupd (%rdx,%rcx,8), %ymm2  # load y[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1   # x*a
    vaddpd  %ymm2, %ymm1, %ymm1   # + y
    vmovupd %ymm1, (%rdx,%rcx,8)  # store y[i..i+3]

    addq    $4, %rcx
    jmp     .Lvec_loop

.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    vmovsd  (%rsi,%rcx,8), %xmm1
    vmovsd  (%rdx,%rcx,8), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rcx,8)

    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
