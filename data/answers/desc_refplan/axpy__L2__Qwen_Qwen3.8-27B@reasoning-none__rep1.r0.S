    .text
    .globl axpy
    .type axpy, @function

axpy:
    # rdi = n, rsi = x, rdx = y, xmm0 = a
    # Compute n & -4 into rax
    movq    %rdi, %rax
    andq    $-4, %rax

    # Broadcast a to all lanes of ymm0
    vmovsd  (%xmm0), %xmm0   # already in xmm0, but we need to broadcast
    # Actually xmm0 contains a. We need to broadcast it to ymm0.
    vbroadcastsd %xmm0, %ymm0

    # Set up loop counter
    xorq    %rcx, %rcx       # i = 0

    # Vector loop: process 4 doubles at a time
    # Condition: i < rax (i.e., 8*i < 8*rax, but we compare element index)
    .Lvec_loop:
    cmpq    %rcx, %rax
    je      .Lvec_done

    # Compute byte offset: 8 * rcx
    leaq    (%rsi, %rcx, 8), %r8
    leaq    (%rdx, %rcx, 8), %r9

    # Load x[i..i+3] and y[i..i+3]
    vmovupd (%r8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1   # a * x[i..i+3]

    vmovupd (%r9), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2   # a*x[i..i+3] + y[i..i+3]

    vmovupd %ymm2, (%r9)

    addq    $4, %rcx
    jmp     .Lvec_loop

.Lvec_done:
    # Scalar loop: process remaining elements one at a time
    cmpq    %rcx, %rdi
    je      .Lscalar_done

.Lscalar_loop:
    cmpq    %rcx, %rdi
    jae     .Lscalar_done

    # byte offset: 8 * rcx
    leaq    (%rsi, %rcx, 8), %r8
    leaq    (%rdx, %rcx, 8), %r9

    # y[i] = y[i] + a * x[i]
    vmulsd  (%r8), %xmm0, %xmm1
    vaddsd  (%r9), %xmm1, %xmm1
    vmovsd  %xmm1, (%r9)

    addq    $1, %rcx
    jmp     .Lscalar_loop

.Lscalar_done:
    vzeroupper
    ret

    .size axpy, .-axpy
