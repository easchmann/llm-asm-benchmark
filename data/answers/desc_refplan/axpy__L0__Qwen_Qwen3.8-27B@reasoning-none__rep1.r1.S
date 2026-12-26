    .text
    .globl axpy
    .type axpy, @function
axpy:
    # rdi = n, rsi = x, rdx = y, xmm0 = a

    # Compute n & -4 for vector loop end
    movq    rax, rdi
    andq    rax, -4

    # Broadcast a to all lanes of ymm0
    vpbroadcastq  ymm0, xmm0

    # Vector loop: process 4 doubles at a time
    # rcx = current element index (0, 4, 8, ...)
    xorl    ecx, ecx
.Lvec_loop:
    cmpq    rcx, rax
    jge     .Lvec_done

    # Compute addresses: rsi + 8*rcx, rdx + 8*rcx
    leaq    r8, [rsi + rcx*8]
    leaq    r9, [rdx + rcx*8]

    # Load x[i..i+3] into ymm1
    vmovupd   ymm1, [r8]
    # Multiply by a
    vmulpd    ymm1, ymm1, ymm0
    # Load y[i..i+3] into ymm2
    vmovupd   ymm2, [r9]
    # Add
    vaddpd    ymm1, ymm1, ymm2
    # Store back to y
    vmovupd   [r9], ymm1

    # Advance index by 4
    addq    rcx, 4
    jmp     .Lvec_loop

.Lvec_done:
    # Scalar part: handle remaining n - rcx elements
    # rcx is now the number of elements processed in vector part (multiple of 4)

    # If rcx == n, we're done
    cmpq    rcx, rdi
    je      .Ldone

    # Scalar loop
.Lscalar_loop:
    # Current index is in rcx
    leaq    r8, [rsi + rcx*8]
    leaq    r9, [rdx + rcx*8]

    # Load x[rcx]
    vmovsd    xmm1, [r8]
    # Multiply by a (a is in low 64 bits of ymm0)
    vmulsd    xmm1, xmm1, ymm0
    # Load y[rcx]
    vmovsd    xmm2, [r9]
    # Add
    vaddsd    xmm1, xmm1, xmm2
    # Store
    vmovsd    [r9], xmm1

    # Advance
    incq    rcx
    cmpq    rcx, rdi
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
