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
    vbroadcastsd %xmm0, %ymm0

    # Calculate number of 4-element vectors and remainder
    movq %rdi, %rax           # rax = n
    shrq $2, %rax             # rax = n / 4 (vector count)
    andq $3, %rdi             # rdi = n % 4 (remainder)
    testq %rax, %rax
    jz .L_scalar_entry        # Jump if n < 4

.L_vector_loop:
    # Load 4 doubles from x and y (unaligned)
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2

    # Compute y = a*x + y
    vmulpd %ymm0, %ymm1, %ymm1    # ymm1 = x * a
    vaddpd %ymm1, %ymm2, %ymm2    # ymm2 = y + a*x

    # Store result to y
    vmovupd %ymm2, (%rdx)

    # Advance pointers
    addq $32, %rsi            # 4 * sizeof(double)
    addq $32, %rdx
    decq %rax
    jnz .L_vector_loop

.L_scalar_entry:
    # Handle remainder elements (n % 4)
    testq %rdi, %rdi
    jz .L_exit

.L_scalar_loop:
    # Scalar operations using low 64 bits of xmm0 (which holds 'a')
    vmovsd (%rsi), %xmm1      # Load x[i]
    vmovsd (%rdx), %xmm2      # Load y[i]
    vmulsd %xmm0, %xmm1, %xmm1 # xmm1 = x[i] * a
    vaddsd %xmm1, %xmm2, %xmm2 # xmm2 = y[i] + a*x[i]
    vmovsd %xmm2, (%rdx)      # Store y[i]

    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .L_scalar_loop

.L_exit:
    # Clear upper halves of YMM registers to avoid AVX-SSE transition penalties
    vzeroupper
    ret

.size axpy, .-axpy
