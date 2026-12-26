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
    xorl    %eax, %eax          # index = 0

    # Number of full 8-element blocks
    movq    %r12, %rcx
    shrl    $3, %ecx

    testq   %rcx, %rcx
    jz      .remainder

.align 4
.loop:
    # Load 8 elements
    vmovdqu     (%r13, %rax, 8), %ymm0        # ymm0 = [a0..a7]

    # Compute sum of all 8 elements
    vextracti128 $1, %ymm0, %xmm1             # xmm1 = [a4, a5, a6, a7]
    vextracti128 $0, %ymm0, %xmm2             # xmm2 = [a0, a1, a2, a3]
    vpaddq     %xmm1, %xmm2, %xmm2            # xmm2 = [s0, s1, s2, s3]
    vpslldq    $16, %xmm2, %xmm1              # xmm1 = [s2, s3, 0, 0]
    vpaddq     %xmm1, %xmm2, %xmm2            # xmm2 = [s0+s2, s1+s3, ...]
    vpslldq    $8, %xmm2, %xmm1               # xmm1 = [s1+s3, ...]
    vpaddq     %xmm1, %xmm2, %xmm2            # xmm2[63:0] = total
    movq       %xmm2, %r11                     # r11 = sum of 8 elements

    # Add running sum to each element
    vmovq        %r15, %xmm3
    vpbroadcastq %xmm3, %ymm3
    vpaddq       %ymm3, %ymm0, %ymm0
    vmovdqu      %ymm0, (%r14, %rax, 8)

    # Update running sum
    addq    %r11, %r15

    # Advance
    addl    $8, %eax
    decq    %rcx
    jnz     .loop

.remainder:
    # Handle remaining 0-7 elements with scalar loop
    movq    %r12, %rcx
    andl    $7, %ecx
    testq   %rcx, %rcx
    jz      .done

.rem_loop:
    movq    (%r13, %rax, 8), %r11
    addq    %r11, %r15
    movq    %r15, (%r14, %rax, 8)
    incl    %eax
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
