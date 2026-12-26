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

    /* Load a0 and a1 into scalar registers */
    movq    (%rsi), %r9       /* r9 = a0 */
    movq    8(%rsi), %r11     /* r11 = a1 */

    /* Compute a0 + a1 */
    addq    %r11, %r9         /* r9 = a0 + a1 */

    /* Construct vector [a1, a0] in xmm1 */
    vmovq   %r11, %xmm1       /* xmm1: low = a1, high = undefined */
    vpermilpd $0x01, %xmm1, %xmm2 /* xmm2: low = high(xmm1)=undef, high = low(xmm1)=a1 */
    vmovq   %r9, %xmm1        /* xmm1: low = a0+a1, high = undefined */
    /* We want [a0, a0+a1]. 
       Currently we have r9=a0+a1, r11=a1. We lost a0? 
       Wait, r9 was a0, then a0+a1. We need a0 for the first element.
       Let's reload or keep a0 separately. 
    */
    movq    (%rsi), %r10      /* r10 = a0 */

    /* Construct vector [a0, a0+a1] in xmm1 */
    vmovq   %r10, %xmm1       /* xmm1: low = a0 */
    vmovq   %xmm1, %xmm2      /* xmm2: low = a0 */
    vpermilpd $0x01, %xmm2, %xmm2 /* xmm2: low = 0, high = a0 (Wait, permilpd 0x01 swaps lanes. 
                                  If xmm2 was [a0, 0], result is [0, a0]. 
                                  But vmovq only sets low. High is 0 from previous? No, undefined.
                                  Let's zero xmm2 first. */
    
    /* Let's do it cleanly: */
    vpxor   %xmm0, %xmm0      /* xmm0 = 0 */
    
    /* Build result vector directly in xmm0 */
    vmovq   %r10, %xmm0       /* xmm0: low = a0, high = 0 (since vpxor zeroed it) */
    vmovq   %xmm0, %xmm1      /* xmm1: low = a0, high = 0 */
    vpermilpd $0x01, %xmm1, %xmm1 /* xmm1: low = 0, high = a0 */
    /* We want [a0, a0+a1]. 
       Lane 0 should be a0.
       Lane 1 should be a0+a1.
       
       Let's use xmm0 for the final result.
       vmovq r10, xmm0 -> [a0, 0]
       We need to add [0, a1] to get [a0, a1]? No.
       We need [a0, a0+a1].
       
       Step 1: Get a0+a1. r9 = a0+a1.
       Step 2: Put a0 in low, a0+a1 in high.
    */
    
    /* Reset xmm0 */
    vpxor   %xmm0, %xmm0
    
    /* Low lane: a0 */
    vmovq   %r10, %xmm0
    
    /* High lane: a0+a1 (r9) */
    /* Create vector with a0+a1 in low, swap to high */
    vmovq   %r9, %xmm1        /* xmm1: [a0+a1, 0] */
    vpermilpd $0x01, %xmm1, %xmm1 /* xmm1: [0, a0+a1] */
    
    /* Add: [a0, 0] + [0, a0+a1] = [a0, a0+a1] */
    vpaddq  %xmm1, %xmm0      /* xmm0: [a0, a0+a1] */

    /* Broadcast r8 (running sum) to both lanes */
    /* We have r8. We want [r8, r8]. */
    vmovq   %r8, %xmm1        /* xmm1: [r8, 0] */
    vpermilpd $0x01, %xmm1, %xmm2 /* xmm2: [0, r8] */
    vpaddq  %xmm2, %xmm1      /* xmm1: [r8, r8] */
    
    /* Add running sum to local prefix sums */
    vpaddq  %xmm1, %xmm0      /* xmm0: [r8+a0, r8+a0+a1] */

    /* Store results to out */
    vmovq   %xmm0, (%rdx)     /* out[0] = r8+a0 */
    vpermilpd $0x01, %xmm0, %xmm1 /* xmm1: [r8+a0+a1, r8+a0] */
    vmovq   %xmm1, 8(%rdx)    /* out[1] = r8+a0+a1 */
    
    /* Update running sum r8 to be the last stored value (out[1]) */
    vmovq   %xmm1, %r8        /* r8 = r8+a0+a1 */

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
