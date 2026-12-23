.text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    /* Arguments:
     *   rdi = n (number of elements)
     *   rsi = a (input array)
     *   rdx = out (output array)
     */
    xorq    %rax, %rax            // running sum = 0
    cmpq    $4, %rdi
    jl      .L_scalar_loop        // if n < 4, go to scalar cleanup

.L_vector_loop:
    /* Load 4 elements (32 bytes) from a */
    vmovdqu (%rsi), %ymm0

    /* Inclusive scan (prefix sum) of the 4 elements in %ymm0 */
    vpxor   %ymm2, %ymm2, %ymm2   // zero register
    vpermq  $0x93, %ymm0, %ymm1   // rotate right by 1 element: [a3, a0, a1, a2]
    vblendpd $0x1, %ymm2, %ymm1, %ymm1  // zero first element: [0, a0, a1, a2]
    vpaddq  %ymm1, %ymm0, %ymm0   // add: [a0, a0+a1, a1+a2, a2+a3]

    vpermq  $0x4E, %ymm0, %ymm1   // rotate right by 2 elements: [a1+a2, a2+a3, a0, a0+a1]
    vblendpd $0x3, %ymm2, %ymm1, %ymm1  // zero first two elements: [0, 0, a0, a0+a1]
    vpaddq  %ymm1, %ymm0, %ymm0   // add: [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    /* Add running sum to all four elements */
    vpbroadcastq %rax, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    /* Store results to out */
    vmovdqu %ymm0, (%rdx)

    /* Update running sum to the last element of the chunk (index 3) */
    vpextrq $3, %ymm0, %rax

    /* Advance pointers and loop counter */
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jge     .L_vector_loop

.L_scalar_loop:
    testq   %rdi, %rdi
    jz      .L_done

.L_scalar_iter:
    movq    (%rsi), %rcx
    addq    %rcx, %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .L_scalar_iter

.L_done:
    vzeroupper
    ret

.size prefix_sum, .-prefix_sum
