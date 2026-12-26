    .text
    .globl axpy
    .type axpy, @function

axpy:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13

    # Copy arguments to callee-saved registers
    movq %rdi, %rbx          # rbx = n
    movq %rsi, %r12          # r12 = x
    movq %rdx, %r13          # r13 = y

    # Broadcast a to all lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Compute vector loop count: rcx = n >> 2
    movq %rbx, %rcx
    shrq $2, %rcx

    # If rcx == 0, skip vector loop
    testq %rcx, %rcx
    jz .remainder

.vector_loop:
    # Load 4 doubles from x and y
    vmovupd (%r12), %ymm1
    vmovupd (%r13), %ymm2

    # ymm2 = a * x + y
    vfmadd231pd %ymm1, %ymm0, %ymm2

    # Store result
    vmovupd %ymm2, (%r13)

    # Advance pointers
    addq $32, %r12
    addq $32, %r13

    # Decrement and loop
    decq %rcx
    jnz .vector_loop

.remainder:
    # rdx = n & 3 (number of remaining elements)
    movq %rbx, %rdx
    andq $3, %rdx

    # If remainder == 0, skip scalar loop
    testq %rdx, %rdx
    jz .cleanup

    # rcx = remainder
    movq %rdx, %rcx

.scalar_loop:
    # Load one double from x and y
    vmovsd (%r12), %xmm1
    vmovsd (%r13), %xmm2

    # xmm1 = a * x + y
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd %xmm2, %xmm1, %xmm1

    # Store result
    vmovsd %xmm1, (%r13)

    # Advance pointers
    addq $8, %r12
    addq $8, %r13

    # Decrement and loop
    decq %rcx
    jnz .scalar_loop

.cleanup:
    # Restore callee-saved registers
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size axpy, .-axpy
