    .text
    .globl axpy
    .type axpy, @function

axpy:
    # Arguments (System V AMD64 ABI):
    #   %rdi = n (long)
    #   %rsi = a (double)
    #   %rdx = x (const double *)
    #   %rcx = y (double *)

    # Check if n == 0
    testq %rdi, %rdi
    je .Ldone

    # Broadcast 'a' from %rsi to %ymm0
    # %rsi is a double value (64 bits) in the low 64 bits of the register
    # vpbroadcastsd broadcasts the low 64 bits of a 64-bit register to all 4 lanes
    vpbroadcastsd %rsi, %ymm0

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
    # Multiply x by a: ymm1 = ymm1 * ymm0
    vmulpd %ymm0, %ymm1
    # Add to y: ymm2 = ymm2 + ymm1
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
    testq %rax, %rax
    je .Ldone

.Lscalar_loop:
    # Load x[i]
    movsd (%rdx), %xmm1
    # Multiply by a: xmm1 = xmm1 * xmm0 (low 64 bits of ymm0 contain 'a')
    mulsd %xmm0, %xmm1
    # Load y[i]
    movsd (%rcx), %xmm2
    # Add: xmm2 = xmm2 + xmm1
    addsd %xmm1, %xmm2
    # Store back to y[i]
    movsd %xmm2, (%rcx)

    # Advance pointers by 8 bytes
    addq $8, %rdx
    addq $8, %rcx

    # Decrement count
    decq %rax
    jnz .Lscalar_loop

.Ldone:
    ret

    .size axpy, .-axpy
