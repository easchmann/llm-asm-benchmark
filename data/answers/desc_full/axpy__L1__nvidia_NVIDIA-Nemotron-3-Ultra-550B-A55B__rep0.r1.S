.section .text
.globl axpy
.type axpy, @function
axpy:
    # Broadcast scalar 'a' (in xmm0) to all 4 lanes of ymm0 (AVX2)
    vbroadcastsd %xmm0, %ymm0

    # Calculate vector loop count (n / 4) and remainder (n % 4)
    movq %rdi, %rcx          # RCX = n
    andq $-4, %rcx           # RCX = n & ~3 (largest multiple of 4 <= n)
    subq %rcx, %rdi          # RDI = n % 4 (remainder: 0, 1, 2, 3)
    sarq $2, %rcx            # RCX = number of 4-element iterations
    jz .Lremainder           # If n < 4, skip vector loop

.Lvector_loop:
    # Load 4 doubles from x
    vmovupd (%rsi), %ymm1
    # Multiply by a: ymm1 = a * x
    vmulpd %ymm0, %ymm1, %ymm1
    # Add y: ymm1 = a*x + y
    vaddpd (%rdx), %ymm1, %ymm1
    # Store result to y
    vmovupd %ymm1, (%rdx)

    # Advance pointers
    addq $32, %rsi
    addq $32, %rdx

    # Loop control
    decq %rcx
    jnz .Lvector_loop

.Lremainder:
    # Handle remaining 0-3 elements using 128-bit / scalar ops
    # xmm0 currently holds {a, a} (low 128 bits of ymm0)
    testq %rdi, %rdi
    jz .Ldone

    cmpq $2, %rdi
    jl .Lscalar1

    # Process 2 elements (128-bit)
    vmovupd (%rsi), %xmm1
    vmulpd %xmm0, %xmm1, %xmm1
    vaddpd (%rdx), %xmm1, %xmm1
    vmovupd %xmm1, (%rdx)

    addq $16, %rsi
    addq $16, %rdx
    subq $2, %rdi

.Lscalar1:
    testq %rdi, %rdi
    jz .Ldone

    # Process 1 element (scalar)
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdx), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)

.Ldone:
    # Clean up upper YMM state for SSE compatibility
    vzeroupper
    ret

.size axpy, .-axpy
