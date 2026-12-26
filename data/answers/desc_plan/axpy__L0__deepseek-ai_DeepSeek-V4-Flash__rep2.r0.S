.globl axpy
axpy:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx

    # Compute vector iterations and remainder
    movq %rdi, %rbx
    shrq $2, %rbx          # rbx = n / 4
    movq %rdi, %rbp
    andq $3, %rbp          # rbp = n % 4

    # Broadcast 'a' to all 4 lanes
    vbroadcastsd %xmm0, %ymm1

    # Setup loop counter
    xorq %r8, %r8          # element index for vector loop
    xorq %rcx, %rcx
    movq %rbx, %rcx        # loop count

    testq %rbx, %rbx
    jz .tail_loop

.vector_loop:
    # Load x[i..i+3] and y[i..i+3]
    vmovupd (%rsi,%r8,8), %ymm2
    vmovupd (%rdx,%r8,8), %ymm3

    # y[i..i+3] = a * x[i..i+3] + y[i..i+3]
    vfmadd231pd %ymm2, %ymm1, %ymm3

    # Store result
    vmovupd %ymm3, (%rdx,%r8,8)

    addq $4, %r8
    decq %rcx
    jnz .vector_loop

.tail_loop:
    testq %rbp, %rbp
    jz .done

    movq %r8, %r9          # tail index = vector processed count

.tail_loop_body:
    movsd (%rsi,%r9,8), %xmm2
    movsd (%rdx,%r9,8), %xmm3
    mulsd %xmm0, %xmm2     # a * x[i]
    addsd %xmm3, %xmm2     # + y[i]
    movsd %xmm2, (%rdx,%r9,8)

    incq %r9
    decq %rbp
    jnz .tail_loop_body

.done:
    vzeroupper             # clear upper ymm state
    popq %rbx
    popq %rbp
    ret
