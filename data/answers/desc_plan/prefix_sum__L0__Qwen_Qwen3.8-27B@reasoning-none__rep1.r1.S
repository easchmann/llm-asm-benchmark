	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
    /*
     * System V AMD64 ABI:
     * rdi = n
     * rsi = a
     * rdx = out
     */

    /*
     * Register allocation:
     * rdi: n (temporarily, then tail count)
     * rsi: a pointer
     * rdx: out pointer
     * rcx: vector loop counter (n / 2)
     * r8: running sum (scalar accumulator)
     * r9: temp for a0
     * r10: temp for a0+a1
     * r11: temp for scalar tail load
     * xmm0, xmm1, xmm2: SIMD temporaries
     */

    /* Initialize running sum to 0 */
    xorq    %r8, %r8

    /* Calculate vector loop count (n / 2) and tail count (n % 2) */
    movq    %rdi, %rcx      /* rcx = n */
    shrq    $1, %rcx        /* rcx = n / 2 */
    andq    $1, %rdi        /* rdi = n % 2 */

.Lvec_loop:
    testq   %rcx, %rcx
    je      .Lscalar_start

    /* Load a0 and a1 */
    vmovq   (%rsi), %xmm1       /* xmm1: low = a0, high = undefined */
    vmovq   %xmm1, %r9          /* r9 = a0 */
    vmovq   8(%rsi), %xmm2      /* xmm2: low = a1, high = undefined */

    /* Compute a0 + a1 */
    vpxor   %xmm0, %xmm0        /* xmm0 = 0 */
    vmovq   %xmm1, %xmm0        /* xmm0: low = a0, high = 0 */
    vpaddq  %xmm0, %xmm2        /* xmm2: low = a1 + a0, high = undefined + 0 */
    vmovq   %xmm2, %r10         /* r10 = a0 + a1 */

    /* Construct vector [a0, a0+a1] in xmm1 */
    vpxor   %xmm1, %xmm1        /* xmm1 = 0 */
    vmovq   %r9, %xmm1          /* xmm1: low = a0, high = 0 */
    vpxor   %xmm2, %xmm2        /* xmm2 = 0 */
    vmovq   %r10, %xmm2         /* xmm2: low = a0+a1, high = 0 */
    
    /* Swap lanes of xmm2 to get [0, a0+a1] */
    /* imm8 = 0x01 selects: lane0 from old lane1, lane1 from old lane0 */
    /* Old: [a0+a1, 0] -> New: [0, a0+a1] */
    vpermilpd $0x01, %xmm2, %xmm2

    /* Add to get [a0, a0+a1] */
    vpaddq  %xmm2, %xmm1        /* xmm1: [a0, a0+a1] */

    /* Broadcast r8 (running sum) to both lanes of xmm0 */
    vmovq   %r8, %xmm0          /* xmm0: [r8, 0] */
    vpermilpd $0x01, %xmm0, %xmm0 /* xmm0: [0, r8] */
    vpaddq  %xmm0, %xmm0        /* xmm0: [r8, r8] */

    /* Add running sum to local prefix sums */
    vpaddq  %xmm0, %xmm1        /* xmm1: [r8+a0, r8+a0+a1] */

    /* Store results to out */
    vmovq   %xmm1, (%rdx)       /* out[0] = r8+a0 */
    
    /* Swap lanes of xmm1 to get [r8+a0+a1, r8+a0] for second store and r8 update */
    vpermilpd $0x01, %xmm1, %xmm1
    vmovq   %xmm1, 8(%rdx)      /* out[1] = r8+a0+a1 */
    
    /* Update running sum r8 to be the last stored value (out[1]) */
    vmovq   %xmm1, %r8          /* r8 = r8+a0+a1 (low 64 bits of swapped xmm1) */

    /* Advance pointers and loop counter */
    addq    $16, %rsi
    addq    $16, %rdx
    decq    %rcx
    jmp     .Lvec_loop

.Lscalar_start:
    /*
     * Scalar tail loop for the remaining 1 element (if n was odd)
     * rdi holds 1 if there is a tail, 0 otherwise.
     */
    testq   %rdi, %rdi
    je      .Ldone

    movq    (%rsi), %r11
    addq    %r11, %r8
    movq    %r8, (%rdx)

.Ldone:
    vzeroupper
    ret
