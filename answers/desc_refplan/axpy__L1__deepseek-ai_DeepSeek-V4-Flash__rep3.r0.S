    .text
    .globl axpy
    .type axpy, @function

axpy:
    # System V: rdi = n, rsi = x, rdx = y, xmm0 = a
    # Compute rax = n & -4 (multiple of 4)
    movq    %rdi, %rax
    andq    $-4, %rax

    # Broadcast a into all lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Initialize index i = 0
    xorl    %ecx, %ecx

    # Vector loop (i < rax)
    cmpq    %rax, %rcx
    jge     .Lscalar_loop

.Lvector_loop:
    # Load x[i..i+3] (unaligned)
    vmovupd (%rsi,%rcx,8), %ymm1
    # Multiply by a
    vmulpd  %ymm0, %ymm1, %ymm1
    # Load y[i..i+3]
    vmovupd (%rdx,%rcx,8), %ymm2
    # Add y[i..i+3]
    vaddpd  %ymm2, %ymm1, %ymm1
    # Store back to y[i..i+3]
    vmovupd %ymm1, (%rdx,%rcx,8)

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lvector_loop

.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    # Load x[i]
    vmovsd  (%rsi,%rcx,8), %xmm1
    # Multiply by a (scalar)
    vmulsd  %xmm0, %xmm1, %xmm1
    # Load y[i]
    vmovsd  (%rdx,%rcx,8), %xmm2
    # Add y[i]
    vaddsd  %xmm2, %xmm1, %xmm1
    # Store y[i]
    vmovsd  %xmm1, (%rdx,%rcx,8)

    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
