    .globl axpy
    .text
    .p2align 4
    .type axpy, @function

axpy:
    # System V calling convention:
    #   rdi = n, rsi = x, rdx = y, xmm0 = a

    # Compute rax = n & -4 (largest multiple of 4 <= n)
    movq    rax, rdi
    andq    rax, $-4

    # Broadcast a (in xmm0) to all 4 lanes of ymm0
    # vmovq xmm0, ymm0 moves the 64-bit value into the low 64 bits of ymm0
    vmovq   ymm0, xmm0
    # Now ymm0 = [a, 0, 0, 0]
    # vpermq with 0x00 copies lane 0 to all 4 lanes
    vpermq  ymm0, ymm0, $0x00

    # rcx = element index, starting at 0
    xorl    ecx, ecx

    # Vector loop: process 4 doubles at a time while rcx < rax
.Lvector_loop:
    cmpq    rcx, rax
    jge     .Lscalar_loop

    # Compute base pointers: x + rcx*8 and y + rcx*8
    leaq    r8, [rsi + rcx*8]
    leaq    r9, [rdx + rcx*8]

    # Load x[rcx..rcx+3] (unaligned)
    vmovupd ymm1, [r8]
    # Multiply by a
    vmulpd  ymm1, ymm1, ymm0
    # Load y[rcx..rcx+3] (unaligned)
    vmovupd ymm2, [r9]
    # Add
    vaddpd  ymm1, ymm1, ymm2
    # Store back to y[rcx..rcx+3]
    vmovupd [r9], ymm1

    # Advance by 4 elements
    addq    rcx, $4
    jmp     .Lvector_loop

    # Scalar loop: process 1 double at a time while rcx < n
.Lscalar_loop:
    cmpq    rcx, rdi
    jge     .Ldone

    # Compute base pointers
    leaq    r8, [rsi + rcx*8]
    leaq    r9, [rdx + rcx*8]

    # Load x[rcx]
    vmovsd  xmm1, [r8]
    # Multiply by a (xmm0 low 64 bits = a)
    vmulsd  xmm1, xmm1, xmm0
    # Load y[rcx]
    vmovsd  xmm2, [r9]
    # Add
    vaddsd  xmm1, xmm1, xmm2
    # Store back to y[rcx]
    vmovsd  [r9], xmm1

    # Advance by 1
    addq    rcx, $1
    jmp     .Lscalar_loop

.Ldone:
    # Clean up AVX state
    vzeroupper
    ret

    .size axpy, .-axpy
