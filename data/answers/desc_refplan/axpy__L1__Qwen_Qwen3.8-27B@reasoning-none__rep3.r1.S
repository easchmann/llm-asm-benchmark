    .globl axpy
    .text
    .p2align 4
    .type axpy, @function

axpy:
    # System V calling convention:
    #   rdi = n, rsi = x, rdx = y, xmm0 = a

    # Compute rax = n & -4 (largest multiple of 4 <= n)
    mov     rax, rdi
    and     rax, $-4

    # Broadcast a (in xmm0) to all 4 lanes of ymm0
    # vmovq zero-extends the 64-bit value in xmm0 to 256 bits
    vmovq   ymm0, xmm0
    # Now ymm0 = [a, 0, 0, 0]
    # vpermq with 0x00 copies lane 0 to all 4 lanes
    vpermq  ymm0, ymm0, $0x00

    # rcx = element index, starting at 0
    xor     rcx, rcx

    # Vector loop: process 4 doubles at a time while rcx < rax
.Lvector_loop:
    cmp     rcx, rax
    jge     .Lscalar_loop

    # Compute base pointers: x + rcx*8 and y + rcx*8
    # Use lea with 64-bit registers
    lea     r8, [rsi + rcx*8]
    lea     r9, [rdx + rcx*8]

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
    add     rcx, $4
    jmp     .Lvector_loop

    # Scalar loop: process 1 double at a time while rcx < n
.Lscalar_loop:
    cmp     rcx, rdi
    jge     .Ldone

    # Compute base pointers
    lea     r8, [rsi + rcx*8]
    lea     r9, [rdx + rcx*8]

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
    add     rcx, $1
    jmp     .Lscalar_loop

.Ldone:
    # Clean up AVX state
    vzeroupper
    ret

    .size axpy, .-axpy
