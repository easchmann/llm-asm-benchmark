/* prefix_sum.S - Inclusive prefix sum using AVX2 */
/* void prefix_sum(long n, const long *a, long *out) */

.text
.global prefix_sum
.type prefix_sum, @function
.p2align 4

prefix_sum:
    /* Arguments:
     *   %rdi = n (number of elements)
     *   %rsi = a (input array)
     *   %rdx = out (output array)
     */
    xorq    %rax, %rax            # running sum = 0
    movq    %rdi, %r8             # save n
    andq    $3, %r8               # %r8 = n % 4 (tail count)
    shrq    $2, %rdi              # %rdi = n / 4 (number of 4-element chunks)
    movq    %rdi, %rcx            # loop counter
    testq   %rcx, %rcx
    jz      .L_tail               # no full chunks

.p2align 4
.L_chunk_loop:
    /* Load 4 elements (256 bits) from a */
    vmovdqu (%rsi), %ymm0

    /* Split into two 128-bit halves */
    vextracti128 $1, %ymm0, %xmm1   # %xmm1 = high 128 bits (elements 2,3)
    /* %xmm0 = low 128 bits (elements 0,1) already in %ymm0's low half */

    /* Inclusive prefix sum on first pair (%xmm0) */
    vpslldq $8, %xmm0, %xmm2        # shift left by 8 bytes: [0, a0]
    vpaddq  %xmm2, %xmm0, %xmm0     # %xmm0 = [a0, a0+a1]

    /* Inclusive prefix sum on second pair (%xmm1) */
    vpslldq $8, %xmm1, %xmm2        # [0, a2]
    vpaddq  %xmm2, %xmm1, %xmm1     # %xmm1 = [a2, a2+a3]

    /* Add sum of first pair (a0+a1) to both elements of second pair */
    vpextrq $1, %xmm0, %r9          # extract a0+a1 (high qword of %xmm0)
    vpbroadcastq %r9, %xmm2         # broadcast to both lanes of %xmm2
    vpaddq  %xmm2, %xmm1, %xmm1     # %xmm1 = [a0+a1+a2, a0+a1+a2+a3]

    /* Add running sum (%rax) to both halves */
    vpbroadcastq %rax, %xmm2        # broadcast running sum
    vpaddq  %xmm2, %xmm0, %xmm0
    vpaddq  %xmm2, %xmm1, %xmm1

    /* Combine halves back into %ymm0 and store */
    vinserti128 $0, %xmm0, %ymm0, %ymm0
    vinserti128 $1, %xmm1, %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx)

    /* Update running sum to last element of this chunk (%xmm1[1]) */
    vpextrq $1, %xmm1, %rax

    /* Advance pointers and loop */
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .L_chunk_loop

.L_tail:
    /* Process remaining 0-3 elements */
    testq   %r8, %r8
    jz      .L_done

.L_tail_loop:
    movq    (%rsi), %r9
    addq    %rax, %r9
    movq    %r9, (%rdx)
    movq    %r9, %rax
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jnz     .L_tail_loop

.L_done:
    ret

.size prefix_sum, .-prefix_sum
