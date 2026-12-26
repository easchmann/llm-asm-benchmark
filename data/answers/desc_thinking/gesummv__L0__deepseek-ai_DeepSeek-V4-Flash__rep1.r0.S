    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Inputs:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8  = x
    # r9  = y

    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move n into r10
    movq %rdi, %r10

    # Broadcast alpha and beta to all lanes
    vbroadcastsd %xmm0, %ymm12   # ymm12 = alpha
    vbroadcastsd %xmm1, %ymm13   # ymm13 = beta

    # Zero r14 (used later for index calculations)
    xorq %r14, %r14

    # Outer loop: i = 0 .. n-1  (pointer i*8)
.Louter:
    cmpq %r10, %r14
    jge .Ldone

    # Calculate base pointers for this i
    movq %r14, %r11
    imulq %r10, %r11            # r11 = i*n
    leaq (%rsi,%r11,8), %rbx   # rbx = A + i*n*8
    leaq (%rdx,%r11,8), %rbp   # rbp = B + i*n*8

    # Zero accumulators for this row
    vxorpd %ymm0, %ymm0, %ymm0   # sumA = 0.0
    vxorpd %ymm1, %ymm1, %ymm1   # sumB = 0.0

    # Inner loop: j = 0 .. n-1  (pointer j*8)
    xorq %r12, %r12              # j = 0 (in elements)
    movq %r10, %r15              # loop counter

.Linner:
    cmpq %r15, %r12
    jge .Linner_done

    # Load A[i*n+j] and B[i*n+j] (scalar)
    movsd (%rbx,%r12,8), %xmm2
    movsd (%rbp,%r12,8), %xmm3

    # Load x[j] (scalar)
    movsd (%r8,%r12,8), %xmm4

    # Multiply: A*x
    vmulsd %xmm4, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0   # sumA += A*x

    # Multiply: B*x
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1   # sumB += B*x

    incq %r12
    jmp .Linner

.Linner_done:
    # tmp[i] = sumA
    vmovsd %xmm0, (%rcx,%r14,8)

    # y[i] = alpha*sumA + beta*sumB
    vmulsd %xmm12, %xmm0, %xmm0
    vmulsd %xmm13, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r9,%r14,8)

    incq %r14
    jmp .Louter

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    vzeroupper
    ret

    .size gesummv, .-gesummv
