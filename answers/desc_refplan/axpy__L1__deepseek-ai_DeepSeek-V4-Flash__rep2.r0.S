    .text
    .globl axpy
    .type axpy, @function

axpy:
    # rdi = n, rsi = x, rdx = y, xmm0 = a
    # Compute rax = n & ~3 (multiple of 4)
    movq    %rdi, %rax
    andq    $-4, %rax

    # Broadcast a into all four lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Vector loop
    xorl    %ecx, %ecx
    cmpq    %rax, %rcx
    jge     .L_scalar_loop

.L_vector_loop:
    # load x[rcx..rcx+3]
    vmovupd (%rsi,%rcx,8), %ymm1
    # ymm1 = a * x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1
    # load y[rcx..rcx+3]
    vmovupd (%rdx,%rcx,8), %ymm2
    # ymm1 = a*x + y
    vaddpd  %ymm2, %ymm1, %ymm1
    # store back to y
    vmovupd %ymm1, (%rdx,%rcx,8)

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .L_vector_loop

.L_scalar_loop:
    cmpq    %rdi, %rcx
    jge     .L_done
    # scalar: y[rcx] += a * x[rcx]
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rcx,8)
    incq    %rcx
    jmp     .L_scalar_loop

.L_done:
    vzeroupper
    ret
    .size axpy, .-axpy
