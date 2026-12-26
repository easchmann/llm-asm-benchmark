    .text
    .globl axpy
    .type axpy, @function

axpy:
    # Arguments (System V AMD64 ABI):
    #   %rdi = n (long)
    #   %rsi = a (double)
    #   %rdx = x (const double *)
    #   %rcx = y (double *)
    #
    # We use AVX (256-bit) for vector processing with 8 doubles per iteration.
    # Remainder handled with scalar (SSE2) loop.

    # Check if n == 0
    testq %rdi, %rdi
    je .Ldone

    # Load 'a' into %xmm0 and broadcast to %ymm0
    # %rsi contains the double 'a'
    movsd %rsi, %xmm0
    vpbroadcastsd %xmm0, %ymm0

    # Save original n in %rax for the main loop
    movq %rdi, %rax

    # Vector loop: process 8 doubles at a time
    # Loop while n >= 8
.Lvec_loop:
    cmpq $8, %rax
    jl .Lscalar_start

    # Load 8 doubles from x
    vmovupd (%rdx), %ymm1
    # Load 8 doubles from y
    vmovupd (%rcx), %ymm2
    # Multiply x by a
    vmulpd %ymm0, %ymm1
    # Add to y
    vaddpd %ymm1, %ymm2
    # Store result back to y
    vmovupd %ymm2, (%rcx)

    # Advance pointers by 64 bytes (8 * 8)
    addq $64, %rdx
    addq $64, %rcx

    # Decrement count by 8
    subq $8, %rax
    jmp .Lvec_loop

.Lscalar_start:
    # Scalar loop for remaining elements (0 to 7)
    # n is in %rax, which is now < 8
    # Use %xmm3 for a*x[i], %xmm4 for y[i]
    testq %rax, %rax
    je .Ldone

.Lscalar_loop:
    # Load x[i]
    movsd (%rdx), %xmm3
    # Multiply by a (use low double of %xmm0)
    mulsd %xmm0, %xmm3
    # Load y[i]
    movsd (%rcx), %xmm4
    # Add
    addsd %xmm3, %xmm4
    # Store back to y[i]
    movsd %xmm4, (%rcx)

    # Advance pointers by 8 bytes
    addq $8, %rdx
    addq $8, %rcx

    # Decrement count
    decq %rax
    jnz .Lscalar_loop

.Ldone:
    ret

    .size axpy, .-axpy
