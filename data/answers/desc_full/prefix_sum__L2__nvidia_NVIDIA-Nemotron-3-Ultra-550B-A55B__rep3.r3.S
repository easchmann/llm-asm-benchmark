/* prefix_sum.S - Inclusive prefix sum using SSE2 (baseline x86-64) */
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
     *
     * Registers:
     *   %rax = running sum (prefix sum of previous chunks)
     *   %rcx = loop counter (n / 2)
     *   %xmm0, %xmm1 = SIMD temporaries
     *   %r9  = temporary for tail element
     */
    xorq    %rax, %rax            # running sum = 0
    movq    %rdi, %rcx            # %rcx = n
    shrq    $1, %rcx              # %rcx = n / 2 (number of 2-element chunks)
    testq   %rcx, %rcx
    jz      .L_after_chunks       # no full 2-element chunks

.p2align 4
.L_chunk_loop:
    /* Load 2 elements (128 bits) from a */
    movdqu  (%rsi), %xmm0         # %xmm0 = [a_i, a_{i+1}]

    /* Inclusive prefix sum on the pair */
    movdqa  %xmm0, %xmm1          # copy
    pslldq  $8, %xmm1             # shift left by 8 bytes: [0, a_i]
    paddq   %xmm1, %xmm0          # %xmm0 = [a_i, a_i + a_{i+1}]

    /* Add running sum to both elements */
    movq    %rax, %xmm1           # low 64 bits = running sum, high 64 bits = 0
    punpcklqdq %xmm1, %xmm1       # broadcast running sum to both lanes: [sum, sum]
    paddq   %xmm1, %xmm0          # add running sum

    /* Store results to out */
    movdqu  %xmm0, (%rdx)

    /* Update running sum to the last element of this chunk (high qword of %xmm0) */
    movhlps %xmm0, %xmm1          # move high 64 bits of %xmm0 to low 64 bits of %xmm1
    movq    %xmm1, %rax           # running sum = last prefix sum

    /* Advance pointers and loop */
    addq    $16, %rsi
    addq    $16, %rdx
    decq    %rcx
    jnz     .L_chunk_loop

.L_after_chunks:
    /* Process remaining element if n is odd */
    testq   $1, %rdi
    jz      .L_done

    movq    (%rsi), %r9           # load last element
    addq    %rax, %r9             # add running sum
    movq    %r9, (%rdx)           # store result

.L_done:
    ret

.size prefix_sum, .-prefix_sum
