    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Compute vector count = n & -4 (round down to multiple of 4)
    movq    %rdi, %rax
    andq    $-4, %rax

    # Broadcast a to all four lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Initialize loop counter i = 0 in rcx
    xorl    %ecx, %ecx

    # Check if vector part should run
    cmpq    %rax, %rcx
    jge     .Lscalar_loop

.Lvector_loop:
    # Load x[i..i+3]
    vmovupd (%rsi,%rcx,8), %ymm1
    # Multiply by a (ymm0) 
    vmulpd  %ymm0, %ymm1, %ymm1
    # Add y[i..i+3] (load from y)
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1
    # Store back to y[i..i+3]
    vmovupd %ymm1, (%rdx,%rcx,8)

    # i += 4
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lvector_loop

.Lscalar_loop:
    # Check if scalar part should run
    cmpq    %rdi, %rcx
    jge     .Ldone

.Lscalar_iter:
    # Load x[i]
    vmulsd  (%rsi,%rcx,8), %xmm0, %xmm1
    # Add y[i]
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1
    # Store back to y[i]
    vmovsd  %xmm1, (%rdx,%rcx,8)

    # i += 1
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_iter

.Ldone:
    # Clear upper parts of ymm registers (AVX-SSE transition)
    vzeroupper
    ret
    .size axpy, .-axpy
