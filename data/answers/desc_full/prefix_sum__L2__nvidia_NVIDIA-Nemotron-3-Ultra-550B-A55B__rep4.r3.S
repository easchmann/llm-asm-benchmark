.section .text
.globl prefix_sum
.type prefix_sum, @function
.align 16
prefix_sum:
    /* System V AMD64 ABI:
     * rdi = n (long)
     * rsi = a (const long*)
     * rdx = out (long*)
     * Return: void
     * Caller-saved: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, ymm0-ymm15
     * Callee-saved: rbx, rbp, r12-r15, rsp
     */

    /* Initialize carry = 0 in rax */
    xorq    %rax, %rax

    /* Vector loop counter: n / 4 */
    movq    %rdi, %rcx
    shrq    $2, %rcx
    testq   %rcx, %rcx
    jz      .Lscalar_loop

.Lvector_loop:
    /* Load 4 elements (32 bytes) from a */
    vmovdqu (%rsi), %ymm0

    /* Inclusive prefix sum within the 4-element chunk (AVX2).
     * Step 1: Add adjacent pairs within 128-bit lanes.
     * ymm0 = [a0, a1, a2, a3] -> ymm1 = [0, a0, 0, a2] (shift left 8 bytes per lane)
     * ymm0 = ymm0 + ymm1 = [a0, a0+a1, a2, a2+a3] */
    vpslldq $8, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    /* Step 2: Propagate sum of first pair (a0+a1) to the high lane.
     * Extract low 128 bits (contains a0, a0+a1). */
    vextracti128 $0, %ymm0, %xmm2
    /* Broadcast the high qword (a0+a1) to both qwords of xmm3. */
    vpunpckhqdq %xmm2, %xmm2, %xmm3
    /* Build ymm1 with zeros in low lane and broadcasted value in high lane. */
    vpxor   %ymm1, %ymm1, %ymm1
    vinserti128 $1, %xmm3, %ymm1, %ymm1
    /* Add to ymm0: [a0, a0+a1, a2, a2+a3] + [0, 0, a0+a1, a0+a1]
     * = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3] */
    vpaddq  %ymm1, %ymm0, %ymm0

    /* Add running carry (in rax) to all 4 elements.
     * Broadcast rax to all 4 qwords of ymm1. */
    vmovq   %rax, %xmm1
    vpunpcklqdq %xmm1, %xmm1, %xmm1   /* duplicate to 128-bit: [carry, carry] */
    vinserti128 $0, %xmm1, %ymm1, %ymm1
    vperm2i128 $0x00, %ymm1, %ymm1, %ymm1  /* duplicate low lane to high lane */
    vpaddq  %ymm1, %ymm0, %ymm0

    /* Store 4 results to out */
    vmovdqu %ymm0, (%rdx)

    /* Update carry with last element of the chunk (qword index 3).
     * Extract high 128 bits to xmm1, then isolate high qword. */
    vextracti128 $1, %ymm0, %xmm1
    vpunpckhqdq %xmm1, %xmm1, %xmm1   /* broadcast high qword to both qwords */
    vmovq   %xmm1, %rax               /* rax = last element */

    /* Advance pointers and loop */
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lvector_loop

.Lscalar_loop:
    /* Handle remaining 0..3 elements */
    movq    %rdi, %r8
    andq    $3, %r8
    testq   %r8, %r8
    jz      .Ldone

.Lscalar_iter:
    movq    (%rsi), %r9       /* load a[i] */
    addq    %r9, %rax         /* carry += a[i] */
    movq    %rax, (%rdx)      /* out[i] = carry */
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jnz     .Lscalar_iter

.Ldone:
    /* Clean upper YMM state for SSE compatibility */
    vzeroupper
    ret

.size prefix_sum, .-prefix_sum
