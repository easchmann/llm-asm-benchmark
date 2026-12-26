.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    /* rdi = n, rsi = a, rdx = out */
    movq    %rdi, %rcx            # rcx = n
    shrq    $1, %rcx              # rcx = n / 2 (number of 2-element chunks)
    xorq    %rax, %rax            # rax = carry = 0
    testq   %rcx, %rcx
    jz      .L_remainder_check    # if n < 2, skip vector loop

.L_vector_loop:
    /* Load 2 elements (128 bits) */
    vmovdqu (%rsi), %xmm0

    /* Inclusive scan within the pair: [a0, a0+a1] */
    vpslldq $8, %xmm0, %xmm1      # xmm1 = [a0, 0] (shift left 8 bytes)
    vpaddq  %xmm1, %xmm0, %xmm0   # xmm0 = [a0+a1, a0]

    /* Add carry from previous iteration */
    vmovq   %rax, %xmm1           # xmm1[63:0] = carry
    vpunpcklqdq %xmm1, %xmm1, %xmm1  # broadcast carry to both qwords
    vpaddq  %xmm1, %xmm0, %xmm0   # xmm0 += carry

    /* Store results */
    vmovdqu %xmm0, (%rdx)

    /* Extract new carry (high 64 bits of xmm0) */
    vpsrldq $8, %xmm0, %xmm1      # xmm1[63:0] = xmm0[127:64] (the pair sum)
    vmovq   %xmm1, %rax           # rax = new carry

    /* Advance pointers */
    addq    $16, %rsi
    addq    $16, %rdx
    decq    %rcx
    jnz     .L_vector_loop

.L_remainder_check:
    /* Handle last element if n is odd */
    testq   $1, %rdi
    jz      .L_done

    movq    (%rsi), %rcx          # load last element a[n-1]
    addq    %rax, %rcx            # add carry
    movq    %rcx, (%rdx)          # store out[n-1]

.L_done:
    vzeroupper
    ret
