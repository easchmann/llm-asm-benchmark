    .text
    .globl axpy
    .type axpy, @function
axpy:
    # System V: rdi = n, rsi = x, rdx = y, xmm0 = a
    # Save original n for scalar loop
    movq    %rdi, %rcx

    # Vector loop bound: multiple of 4 <= n
    movq    %rdi, %rax
    andq    $-4, %rax

    # Broadcast a (in xmm0, low 64 bits) to all 4 lanes of ymm0.
    # Use a stack temporary since vbroadcastsd reads from memory.
    subq    $16, %rsp
    movsd   %xmm0, (%rsp)
    vbroadcastsd (%rsp), %ymm0
    addq    $16, %rsp

    # Vector loop: process 4 doubles at a time while count < rax
    # r8 = index (multiple of 4)
    xorl    %r8d, %r8d

.Lvec_test:
    cmpq    %r8, %rax
    jae     .Lscalar

.Lvec_body:
    # base = rsi + r8*8 for x, rdx + r8*8 for y
    vmovupd (%rsi,%r8,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rdx,%r8,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm1
    vmovupd %ymm1, (%rdx,%r8,8)

    addq    $4, %r8
    jmp     .Lvec_test

.Lscalar:
    # Remaining elements = n - r8 (r8 is number of elements done in vector part)
    subq    %r8, %rcx          # rcx = remaining count
    testq   %rcx, %rcx
    je      .Ldone

    # r8 holds the current index into the arrays for scalar part
.Lscalar_loop:
    vmulsd  (%rsi,%r8,8), %xmm0, %xmm1
    vaddsd  (%rdx,%r8,8), %xmm1, %xmm1
    movsd   %xmm1, (%rdx,%r8,8)

    addq    $1, %r8
    decq    %rcx
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy
