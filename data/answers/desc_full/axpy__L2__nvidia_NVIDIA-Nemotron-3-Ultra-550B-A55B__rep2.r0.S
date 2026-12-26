.section .text
.global axpy
.type axpy, @function
axpy:
    # System V AMD64 ABI:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (const double*)
    # rdx = y (double*)

    # Broadcast scalar 'a' to all 4 lanes of a 256-bit register
    vbroadcastsd ymm0, xmm0

    # Calculate number of 4-element vectors
    mov     rax, rdi
    shr     rax, 2              # rax = n / 4
    test    rax, rax
    jz      .L_scalar_entry     # Jump if n < 4

.L_vector_loop:
    # Load 4 doubles from x and y (unaligned)
    vmovupd ymm1, [rsi]
    vmovupd ymm2, [rdx]

    # Compute y = a*x + y
    vmulpd  ymm1, ymm1, ymm0    # ymm1 = x * a
    vaddpd  ymm2, ymm2, ymm1    # ymm2 = y + a*x

    # Store result to y
    vmovupd [rdx], ymm2

    # Advance pointers
    add     rsi, 32             # 4 * sizeof(double)
    add     rdx, 32
    dec     rax
    jnz     .L_vector_loop

.L_scalar_entry:
    # Handle remainder elements (n % 4)
    and     rdi, 3              # rdi = n % 4
    test    rdi, rdi
    jz      .L_exit

.L_scalar_loop:
    # Scalar operations using low 64 bits of xmm0 (which holds 'a')
    vmovsd  xmm1, [rsi]         # Load x[i]
    vmovsd  xmm2, [rdx]         # Load y[i]
    vmulsd  xmm1, xmm1, xmm0    # xmm1 = x[i] * a
    vaddsd  xmm2, xmm2, xmm1    # xmm2 = y[i] + a*x[i]
    vmovsd  [rdx], xmm2         # Store y[i]

    add     rsi, 8
    add     rdx, 8
    dec     rdi
    jnz     .L_scalar_loop

.L_exit:
    # Clear upper halves of YMM registers to avoid AVX-SSE transition penalties
    vzeroupper
    ret

.size axpy, .-axpy
