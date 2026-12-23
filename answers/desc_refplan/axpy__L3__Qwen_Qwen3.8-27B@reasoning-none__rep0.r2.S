    .text
    .globl axpy
    .type axpy, @function

axpy:
    # rdi = n, rsi = x, rdx = y, xmm0 = a
    movq    %rdi, %r8           # r8 = n
    movq    %rsi, %r10          # r10 = x
    movq    %rdx, %r11          # r11 = y

    # Broadcast a to ymm0
    vbroadcastsd %xmm0, %ymm0

    # Compute vector limit: n & -4
    movq    %r8, %rax
    andq    $-4, %rax

    # Vector loop: process 4 doubles at a time
    # rcx = index (0-based)
    xorl    %ecx, %ecx

    # Check if there's any vector work
    cmpq    %rcx, %rax
    jge     .Lscalar

.Lvector_loop:
    # Address for x: r10 + rcx*8
    leaq    (%r10, %rcx, 8), %r9
    vmovupd (%r9), %ymm1

    # Address for y: r11 + rcx*8
    leaq    (%r11, %rcx, 8), %rbx
    vmovupd (%rbx), %ymm2

    # y[i..i+3] += a * x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2

    # Store back to y
    vmovupd %ymm2, (%rbx)

    # Advance by 4
    addq    $4, %rcx

    # Check loop condition
    cmpq    %rcx, %rax
    jl      .Lvector_loop

.Lscalar:
    # Scalar loop: from rcx to r8 (exclusive)
    cmpq    %rcx, %r8
    jge     .Ldone

.Lscalar_loop:
    # Load x[rcx], multiply by a, add y[rcx], store to y[rcx]
    leaq    (%r10, %rcx, 8), %r9
    leaq    (%r11, %rcx, 8), %rbx

    vmulsd  (%r9), %xmm0, %xmm1
    vaddsd  (%rbx), %xmm1, %xmm1
    vmovsd  %xmm1, (%rbx)

    addq    $1, %rcx
    cmpq    %rcx, %r8
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
