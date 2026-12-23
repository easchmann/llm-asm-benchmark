.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    /* RDI = n (count), RSI = a (input), RDX = out (output) */

    /* Initialize running sum to 0 */
    xorq    %r8, %r8            # R8 = running prefix sum (scalar)

    /* Compute number of 2-element chunks: RCX = n >> 1 */
    movq    %rdi, %rcx
    shrq    $1, %rcx
    jz      1f                  # If n < 2, skip vector loop

    /* Vector loop: process two int64 elements per iteration */
    .p2align 4
2:
    /* Load two elements from input */
    vmovdqu (%rsi), %xmm0       # xmm0 = [a0, a1] (unaligned load)

    /* Inclusive scan within the 2-element chunk:
     * xmm0 = [a0, a1] -> [a0, a0+a1] */
    vpsrldq $8, %xmm0, %xmm1    # xmm1 = [0, a0] (shift right by 8 bytes)
    vpaddq  %xmm1, %xmm0, %xmm0 # xmm0 = [a0, a0+a1]

    /* Broadcast running sum to both 64-bit lanes (SSE2 compatible) */
    vmovq   %r8, %xmm1          # Move scalar running sum to xmm1 low 64 bits (zeroes high)
    vpunpcklqdq %xmm1, %xmm1, %xmm1  # Broadcast low 64 bits to both lanes

    /* Add running sum to both elements */
    vpaddq  %xmm1, %xmm0, %xmm0 # xmm0 = [R8+a0, R8+a0+a1]

    /* Store results to output */
    vmovdqu %xmm0, (%rdx)

    /* Update running sum = high 64 bits of xmm0 (R8 + a0 + a1) */
    vpextrq $1, %xmm0, %r8

    /* Advance pointers by 16 bytes (2 elements) */
    addq    $16, %rsi
    addq    $16, %rdx

    /* Loop */
    decq    %rcx
    jnz     2b

    /* Remainder handling for odd n */
1:
    testq   $1, %rdi            # Check if n is odd
    jz      3f

    /* Process the final single element */
    movq    (%rsi), %r9         # Load last element
    addq    %r8, %r9            # Add running sum
    movq    %r9, (%rdx)         # Store to output

3:
    ret
.size prefix_sum, .-prefix_sum
