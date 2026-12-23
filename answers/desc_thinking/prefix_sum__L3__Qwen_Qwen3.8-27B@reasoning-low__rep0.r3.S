    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # a
    movq    %rdx, %r14          # out
    xorq    %r15, %r15          # running sum = 0
    xorq    %rax, %rax          # index = 0

    # Number of full 4-element blocks
    movq    %r12, %rcx
    shrq    $2, %rcx

    testq   %rcx, %rcx
    jz      .remainder

.align 4
.loop:
    # Load 4 elements
    vmovdqu     (%r13, %rax, 8), %ymm0        # [a0, a1, a2, a3]

    # Step 1: compute [0, a0, a1, a2] and add to ymm0
    vextracti128 $0, %ymm0, %xmm2             # xmm2 = [a0, a1]
    vextracti128 $1, %ymm0, %xmm3             # xmm3 = [a2, a3]
    vpslldq    $8, %xmm2, %xmm4               # xmm4 = [0, a0]
    vpsrldq    $8, %xmm2, %xmm5               # xmm5 = [a1, 0]
    vpslldq    $8, %xmm3, %xmm6               # xmm6 = [0, a2]
    vpor       %xmm6, %xmm5, %xmm5            # xmm5 = [a1, a2]
    vinserti128 $0, %xmm4, %ymm0, %ymm1       # ymm1 = [0, a0, a2, a3]
    vinserti128 $1, %xmm5, %ymm1, %ymm1       # ymm1 = [0, a0, a1, a2]
    vpaddq     %ymm1, %ymm0, %ymm0            # [a0, a0+a1, a1+a2, a2+a3]

    # Step 2: compute [0, 0, a0, a0+a1] and add to ymm0
    vextracti128 $0, %ymm0, %xmm2             # xmm2 = [a0, a0+a1]
    vxorps     %ymm1, %ymm1, %ymm1            # ymm1 = 0
    vinserti128 $1, %xmm2, %ymm1, %ymm1       # ymm1 = [0, 0, a0, a0+a1]
    vpaddq     %ymm1, %ymm0, %ymm0            # [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # Extract total (element at index 3)
    vextracti128 $1, %ymm0, %xmm2             # xmm2 = [s2, s3]
    vpsrlq     $64, %xmm2, %xmm3              # xmm3 = [0, s3]
    movq       %xmm3, %r11                     # r11 = s3

    # Add running sum to each element
    vmovq        %r15, %xmm1
    vpbroadcastq %xmm1, %ymm1
    vpaddq       %ymm1, %ymm0, %ymm0

    # Store result
    vmovdqu     %ymm0, (%r14, %rax, 8)

    # Update running sum
    addq       %r11, %r15

    # Advance
    addq    $4, %rax
    decq    %rcx
    jnz     .loop

.remainder:
    # Handle remaining 0-3 elements with scalar loop
    movq    %r12, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .done

.rem_loop:
    movq    (%r13, %rax, 8), %r11
    addq    %r11, %r15
    movq    %r15, (%r14, %rax, 8)
    addq    $1, %rax
    decq    %rcx
    jnz     .rem_loop

.done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size prefix_sum, .-prefix_sum
