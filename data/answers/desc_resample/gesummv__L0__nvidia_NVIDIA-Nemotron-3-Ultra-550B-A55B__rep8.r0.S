.globl gesummv
.type gesummv, @function
gesummv:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register assignment:
    # %rdi = n, %xmm0 = alpha, %xmm1 = beta
    # %rsi = A, %rdx = B, %rcx = tmp, %r8 = x, %r9 = y

    movq    %rdi, %rbx            # rbx = n
    movq    %rsi, %r14            # r14 = current row of A
    movq    %rdx, %r15            # r15 = current row of B
    leaq    (%rbx,%rbx,8), %r11   # r11 = n*8 (row stride in bytes)  (rbx*8)
    movq    %rbx, %r10
    andq    $-4, %r10             # r10 = n & ~3 (vector loop limit)

    # Save alpha and beta in xmm8, xmm9 for later scalar use
    vmovsd  %xmm0, %xmm8          # alpha
    vmovsd  %xmm1, %xmm9          # beta
    # Broadcast alpha and beta to ymm2, ymm3
    vbroadcastsd %xmm0, %ymm2
    vbroadcastsd %xmm1, %ymm3

    xorq    %r12, %r12            # i = 0

.outer_loop:
    cmpq    %r12, %rbx
    jge     .outer_done

    # Zero vector accumulators
    vxorpd  %ymm4, %ymm4, %ymm4   # sumA
    vxorpd  %ymm5, %ymm5, %ymm5   # sumB

    xorq    %r13, %r13            # j = 0

.vector_loop:
    cmpq    %r13, %r10
    jge     .remainder_loop

    # Load 4 doubles from A, B, x
    vmovupd (%r14,%r13,8), %ymm0
    vmovupd (%r15,%r13,8), %ymm1
    vmovupd (%r8,%r13,8),  %ymm6

    # Multiply and accumulate
    vmulpd  %ymm6, %ymm0, %ymm0
    vmulpd  %ymm6, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm4, %ymm4
    vaddpd  %ymm1, %ymm5, %ymm5

    addq    $4, %r13
    jmp     .vector_loop

.remainder_loop:
    cmpq    %r13, %rbx
    jge     .horizontal_sum

    # Scalar remainder
    vmovsd  (%r14,%r13,8), %xmm0
    vmovsd  (%r15,%r13,8), %xmm1
    vmovsd  (%r8,%r13,8),  %xmm6
    vmulsd  %xmm6, %xmm0, %xmm0
    vmulsd  %xmm6, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm4, %xmm4   # accumulate into low lane of ymm4
    vaddsd  %xmm1, %xmm5, %xmm5   # accumulate into low lane of ymm5

    incq    %r13
    jmp     .remainder_loop

.horizontal_sum:
    # Horizontal sum of ymm4 (sumA) -> xmm4[63:0]
    vextractf128 $1, %ymm4, %xmm7
    vaddpd  %xmm7, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4

    # Horizontal sum of ymm5 (sumB) -> xmm5[63:0]
    vextractf128 $1, %ymm5, %xmm7
    vaddpd  %xmm7, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5

    # Store tmp[i] = sumA
    vmovsd  %xmm4, (%rcx,%r12,8)

    # y[i] = alpha*sumA + beta*sumB
    vmulsd  %xmm8, %xmm4, %xmm4   # alpha * sumA
    vmulsd  %xmm9, %xmm5, %xmm5   # beta * sumB
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9,%r12,8)

    # Advance to next row
    addq    %r11, %r14
    addq    %r11, %r15
    incq    %r12
    jmp     .outer_loop

.outer_done:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv
