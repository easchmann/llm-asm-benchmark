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

    # Vectorized loop: process 4 doubles at a time
.Lvector_loop:
    cmpq $4, %r12
    jb .Lscalar_loop

    # Load 4 doubles from x into ymm0
    vmovupd (%rsi), %ymm0
    # Multiply by a (xmm0) broadcast to ymm
    vmulpd %xmm0, %ymm0, %ymm0
    # Load 4 doubles from y into ymm1
    vmovupd (%rdx), %ymm1
    # Add
    vaddpd %ymm0, %ymm1, %ymm1
    # Store back to y
    vmovupd %ymm1, (%rdx)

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
    vmovsd (%rsi), %xmm1
    # Multiply by a
    vmulsd %xmm0, %xmm1, %xmm1
    # Load double from y
    vmovsd (%rdx), %xmm2
    # Add
    vaddsd %xmm1, %xmm2, %xmm2
    # Store back to y
    vmovsd %xmm2, (%rdx)

    # Advance pointers
    addq $8, %rsi
    addq $8, %rdx
    subq $1, %r12

    # Check if more
    testq %r12, %r12
    jnz .Lscalar_loop

.Ldone:
    # Clear upper parts of YMM registers if needed (not strictly required)
    vzeroupper
    ret

    .section .note.GNU-stack,"",@progbits
