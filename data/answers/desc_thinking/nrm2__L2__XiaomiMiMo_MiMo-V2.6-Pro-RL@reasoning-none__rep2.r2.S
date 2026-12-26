    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # Arguments: n = %rdi, x = %rsi
    # Return value: %xmm0

    # Initialize two accumulator vectors to 0.0 to break dependency chains
    vxorpd %ymm4, %ymm4, %ymm4
    vxorpd %ymm5, %ymm5, %ymm5

    # Number of 4-double blocks to process
    movq %rdi, %rax
    shrq $2, %rax

    testq %rax, %rax
    jz .L_cleanup

.L_loop:
    vmovapd (%rsi), %ymm1

    # Square elements
    vmulpd %ymm1, %ymm1, %ymm1

    # Accumulate into two separate sums
    vaddpd %ymm1, %ymm4, %ymm4
    vaddpd %ymm1, %ymm5, %ymm5

    addq $32, %rsi
    decq %rax
    jnz .L_loop

.L_cleanup:
    # Combine accumulators
    vaddpd %ymm5, %ymm4, %ymm4

    # Horizontal sum of ymm4 from low bits
    vextractf128 $1, %ymm4, %xmm2
    vaddpd %xmm2, %xmm4, %xmm4      # [ (x0+x2), (x1+x3) ]
    vshufpd $1, %xmm4, %xmm4, %xmm3 # swap halves into xmm3[0]
    vaddsd %xmm3, %xmm4, %xmm4      # xmm4[0] = x0+x2+x1+x3

    # Handle tail elements (n % 4)
    movq %rdi, %rdx
    andq $3, %rdx
    jz .L_square_root

.L_tail:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm4, %xmm4
    addq $8, %rsi
    decq %rdx
    jnz .L_tail

.L_square_root:
    # Total sum of squares in low 64 bits of xmm4
    vsqrtsd %xmm4, %xmm4, %xmm0

    vzeroupper
    ret

    .size nrm2, .-nrm2
