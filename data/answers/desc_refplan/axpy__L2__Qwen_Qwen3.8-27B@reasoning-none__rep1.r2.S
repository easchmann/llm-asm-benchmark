    .text
    .globl axpy
    .type axpy, @function

axpy:
    # rdi = n, rsi = x, rdx = y, xmm0 = a

    # Compute rax = n & -4 (n rounded down to multiple of 4)
    movq    %rdi, %rax
    andq    $-4, %rax

    # Broadcast scalar a in xmm0 to all four lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # i = 0
    xorq    %rcx, %rcx

    # Vector loop: process 4 doubles at a time while rcx < rax
.Lvec_loop:
    cmpq    %rcx, %rax
    jae     .Lvec_done

    # Address for x[i..i+3]: rsi + 8*rcx
    leaq    (%rsi, %rcx, 8), %r8
    # Address for y[i..i+3]: rdx + 8*rcx
    leaq    (%rdx, %rcx, 8), %r9

    # Load x[i..i+3]
    vmovupd (%r8), %ymm1
    # ymm1 = a * x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1

    # Load y[i..i+3]
    vmovupd (%r9), %ymm2
    # ymm2 = a*x[i..i+3] + y[i..i+3]
    vaddpd  %ymm1, %ymm2, %ymm2

    # Store back to y
    vmovupd %ymm2, (%r9)

    addq    $4, %rcx
    jmp     .Lvec_loop

.Lvec_done:
    # Scalar loop for remaining elements: while rcx < n
    cmpq    %rcx, %rdi
    jae     .Lscalar_done

.Lscalar_loop:
    # Address for x[i]: rsi + 8*rcx
    leaq    (%rsi, %rcx, 8), %r8
    # Address for y[i]: rdx + 8*rcx
    leaq    (%rdx, %rcx, 8), %r9

    # xmm1 = a * x[i]
    vmulsd  (%r8), %xmm0, %xmm1
    # xmm1 = xmm1 + y[i]
    vaddsd  (%r9), %xmm1, %xmm1
    # Store back to y[i]
    vmovsd  %xmm1, (%r9)

    addq    $1, %rcx
    cmpq    %rcx, %rdi
    jb      .Lscalar_loop

.Lscalar_done:
    vzeroupper
    ret

    .size axpy, .-axpy
