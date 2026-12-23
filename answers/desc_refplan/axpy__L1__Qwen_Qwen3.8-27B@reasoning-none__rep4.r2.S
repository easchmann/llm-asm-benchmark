    .text
    .globl axpy
    .type axpy, @function

axpy:
    # Arguments (System V):
    # rdi = n
    # rsi = x
    # rdx = y
    # xmm0 = a

    # rcx = n (save for scalar loop)
    movq    %rdi, %rcx

    # rax = n rounded down to multiple of 4 (element count for vector part)
    andq    $-4, %rdi
    movq    %rdi, %rax

    # Broadcast a into ymm0
    vbroadcastsd %xmm0, %ymm0

    # rdi = 0 (element index in elements, we'll use bytes offset)
    # Actually let's use element index and compute byte offset
    # Let's use rcx as element index for both loops
    # Reset rcx = n
    movq    %rdi, %rcx   # Wait, rdi was modified. Let me restructure.

    # Let me redo this more carefully.
    
    # Save n in rcx
    movq    %rdi, %rcx

    # rax = n & ~3 (vector count in elements)
    andq    $-4, %rdi
    movq    %rdi, %rax

    # Broadcast a into ymm0
    vbroadcastsd %xmm0, %ymm0

    # Use rdi as element index starting at 0
    xorl    %edi, %edi

    # Vector loop: while rdi < rax, step 4
    testq   %rax, %rax
    jle     .Lscalar_start

.Lvector_loop:
    # Byte offset = 8 * rdi
    # x[i..i+3] from rsi + 8*rdi
    vmovupd (%rsi, %rdi, 8), %ymm1       # ymm1 = x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1           # ymm1 = a * x[i..i+3]
    vaddpd  (%rdx, %rdi, 8), %ymm1, %ymm1 # ymm1 += y[i..i+3]
    vmovupd %ymm1, (%rdx, %rdi, 8)         # store to y[i..i+3]

    addq    $4, %rdi
    cmpq    %rax, %rdi
    jl      .Lvector_loop

.Lscalar_start:
    # Scalar loop: while rdi < rcx, step 1
    testq   %rcx, %rcx
    jle     .Ldone

.Lscalar_loop:
    # y[i] = y[i] + a * x[i]
    vmulsd  (%rsi, %rdi, 8), %xmm0, %xmm1  # xmm1 = a * x[i]
    vaddsd  (%rdx, %rdi, 8), %xmm1, %xmm1  # xmm1 = a*x[i] + y[i]
    vmovsd  %xmm1, (%rdx, %rdi, 8)         # store to y[i]

    addq    $1, %rdi
    cmpq    %rcx, %rdi
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
