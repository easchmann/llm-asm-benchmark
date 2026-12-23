    .text
    .globl axpy
    .type axpy, @function
axpy:
    # rdi = n, rsi = x, rdx = y, xmm0 = a
    # Compute rax = n & -4 (round down to multiple of 4)
    movq    %rdi, %rax
    andq    $-4, %rax

    # Broadcast a to ymm0
    vbroadcastsd %xmm0, %ymm0

    xorl    %ecx, %ecx          # i = 0

    # Vector loop: while (i < rax) step 4
    cmpq    %rax, %rcx
    jge     .Lscalar_loop
.Lvector_loop:
    # Load x[i..i+3]
    vmovupd (%rsi,%rcx,8), %ymm1
    # ymm1 = a * x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1
    # Load y[i..i+3]
    vmovupd (%rdx,%rcx,8), %ymm2
    # ymm1 = a*x + y
    vaddpd  %ymm2, %ymm1, %ymm1
    # Store result to y
    vmovupd %ymm1, (%rdx,%rcx,8)
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lvector_loop

    # Scalar loop: while (i < n) step 1
.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1   # load x[i]
    vmulsd  %xmm0, %xmm1, %xmm1    # multiply by a
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1  # add y[i]
    vmovsd  %xmm1, (%rdx,%rcx,8)   # store y[i]
    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy
