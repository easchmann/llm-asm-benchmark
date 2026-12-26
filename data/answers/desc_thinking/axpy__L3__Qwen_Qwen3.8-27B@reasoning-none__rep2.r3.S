    .text
    .globl axpy
    .type axpy, @function
    .size axpy, .-axpy

axpy:
    # Arguments (System V, x86-64):
    # %rdi  = n
    # %xmm0 = a
    # %rsi  = x
    # %rdx  = y

    # Save n in a callee-saved register for our loop
    movq %rdi, %r12

    # Broadcast a to YMM register for use with YMM operations
    # a is in xmm0, we need it in a ymm register
    # Use vmovddup to broadcast the low double to all 4 lanes
    vmovddup %xmm0, %ymm1

    # Vectorized loop: process 4 doubles at a time
.Lvector_loop:
    cmpq $4, %r12
    jb .Lscalar_loop

    # Load 4 doubles from x into ymm0
    vmovupd (%rsi), %ymm0
    # Multiply by a (ymm1)
    vmulpd %ymm1, %ymm0, %ymm0
    # Load 4 doubles from y into ymm2
    vmovupd (%rdx), %ymm2
    # Add
    vaddpd %ymm0, %ymm2, %ymm2
    # Store back to y
    vmovupd %ymm2, (%rdx)

    # Advance pointers
    addq $32, %rsi
    addq $32, %rdx
    subq $4, %r12

    # Check if we have at least 4 more
    cmpq $4, %r12
    jge .Lvector_loop

.Lscalar_loop:
    testq %r12, %r12
    jz .Ldone

    # Load double from x
    vmovsd (%rsi), %xmm3
    # Multiply by a
    vmulsd %xmm0, %xmm3, %xmm3
    # Load double from y
    vmovsd (%rdx), %xmm4
    # Add
    vaddsd %xmm3, %xmm4, %xmm4
    # Store back to y
    vmovsd %xmm4, (%rdx)

    # Advance pointers
    addq $8, %rsi
    addq $8, %rdx
    subq $1, %r12

    # Check if more
    testq %r12, %r12
    jnz .Lscalar_loop

.Ldone:
    # Clear upper parts of YMM registers if needed
    vzeroupper
    ret

    .section .note.GNU-stack,"",@progbits
