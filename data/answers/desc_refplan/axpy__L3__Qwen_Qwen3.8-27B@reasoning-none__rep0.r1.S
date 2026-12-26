    .text
    .globl axpy
    .type axpy, @function

axpy:
    # rdi = n, rsi = x, rdx = y, xmm0 = a
    movq    %rdi, %r12          # save n in r12
    movq    %rsi, %r8           # save x in r8
    movq    %rdx, %r9           # save y in r9

    # Broadcast a to ymm0
    vbroadcastsd %xmm0, %ymm0

    # Compute vector limit: n & -4
    movq    %r12, %rax
    andq    $-4, %rax

    # Vector loop: process 4 doubles at a time
    # rcx = index (0-based)
    xorl    %ecx, %ecx

    # Check if there's any vector work
    cmpq    %rcx, %rax
    jge     .Lscalar

.Lvector_loop:
    # Address for x: r8 + rcx*8
    leaq    (%r8, %rcx, 8), %r10
    vmovupd (%r10), %ymm1

    # Address for y: r9 + rcx*8
    leaq    (%r9, %rcx, 8), %r11
    vmovupd (%r11), %ymm2

    # y[i..i+3] += a * x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1

    # Add to y
    vaddpd  %ymm1, %ymm2, %ymm2

    # Store back to y
    vmovupd %ymm2, (%r11)

    # Advance by 4
    addq    $4, %rcx

    # Check loop condition
    cmpq    %rcx, %rax
    jl      .Lvector_loop

.Lscalar:
    # Scalar loop: from rcx to r12 (exclusive)
    cmpq    %rcx, %r12
    jge     .Ldone

.Lscalar_loop:
    # Load x[rcx], multiply by a, add y[rcx], store to y[rcx]
    leaq    (%r8, %rcx, 8), %r10
    leaq    (%r9, %rcx, 8), %r11

    vmulsd  (%r10), %xmm0, %xmm1
    vaddsd  (%r11), %xmm1, %xmm1
    vmovsd  %xmm1, (%r11)

    addq    $1, %rcx
    cmpq    %rcx, %r12
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
