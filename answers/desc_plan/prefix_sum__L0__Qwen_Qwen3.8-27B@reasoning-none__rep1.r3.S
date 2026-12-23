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
     * rdi: n (initially), then tail count (0 or 1)
     * rsi: a pointer
     * rdx: out pointer
     * rcx: vector loop counter (n / 2)
     * r8: running sum (scalar accumulator, initialized to 0)
     * r9: temp for a0
     * r10: temp for a0+a1
     * r11: temp for a1 / scalar tail load
     * xmm0: result vector [out0, out1]
     * xmm1: temp vector
     * xmm2: temp vector
     */

    /* Initialize running sum to 0 */
    xorq    %r8, %r8

    /* Calculate vector loop count (n / 2) and tail count (n % 2) */
    movq    %rdi, %rcx
    shrq    $1, %rcx
    andq    $1, %rdi

.Lvec_loop:
    testq   %rcx, %rcx
    je      .Lscalar_start

    /* Load a0 and a1 from a[rsi] */
    movq    (%rsi), %r9
    movq    8(%rsi), %r11

    /* Compute prefix sums for the pair [a0, a1]:
       local0 = a0
       local1 = a0 + a1
    */
    movq    %r9, %r10          /* r10 = a0 */
    addq    %r11, %r9          /* r9  = a0 + a1 */

    /* Construct vector [a0, a0+a1] in xmm0
       We want xmm0 to hold [local0, local1] = [a0, a0+a1]
       local0 is in r10 (a0)
       local1 is in r9  (a0+a1)
       
       We can use vmovq to put a0 in low, then put a0+a1 in high.
       But vmovq to high is not direct. We can use:
       1. vmovq r10, xmm0  -> [a0, old_high]
       2. We need to set high to a0+a1.
       
       Alternatively:
       vmovq r10, xmm0       -> [a0, x]
       vmovq r9, xmm1        -> [a0+a1, y]
       vpermilpd $0x00, xmm1, xmm1 -> [a0+a1, y] (no change for low)
       Wait, we want high of xmm0 to be r9.
       
       Let's build it as:
       xmm0 = [a0, 0]  (using vpxor first? or just vmovq which zeros high? 
       vmovq moves 64 bits to low, and zeros high. Yes, vmovq zeroes the other 64 bits.)
       So:
       vmovq r10, xmm0  -> xmm0 = [a0, 0]
       
       Now we need to add a1 to the high part? No, high part should be a0+a1.
       We have [a0, 0]. We need [a0, a0+a1].
       So we need to add [0, a1] to xmm0.
       How to get [0, a1]?
       vmovq r11, xmm1  -> xmm1 = [a1, 0]
       vpermilpd $0x01, xmm1, xmm1 -> xmm1 = [0, a1]
       
       vpaddq xmm1, xmm0 -> xmm0 = [a0, a0+a1]
    */
    vpxor   %xmm0, %xmm0, %xmm0  /* Clear xmm0 (safety, though vmovq zeroes high) */
    vmovq   %r10, %xmm0           /* xmm0 = [a0, 0] */
    
    vmovq   %r11, %xmm1           /* xmm1 = [a1, 0] */
    vpermilpd $0x01, %xmm1, %xmm1 /* xmm1 = [0, a1] */
    
    vpaddq  %xmm1, %xmm0, %xmm0   /* xmm0 = [a0, a0+a1] */

    /* Now add the running sum r8 to both lanes.
       We need to broadcast r8 to [r8, r8] and add to xmm0.
       Alternatively, we can add r8 to low lane and r8 to high lane.
       Since vmovq zeroes high, we can't easily broadcast r8 to high without another instruction.
       
       Let's construct [r8, r8]:
       vmovq r8, xmm1  -> [r8, 0]
       vpermilpd $0x01, xmm1, xmm2 -> [0, r8]
       vpaddq xmm2, xmm1 -> [r8, r8]
       
       Then vpaddq [r8, r8] into xmm0.
    */
    vmovq   %r8, %xmm1
    vpermilpd $0x01, %xmm1, %xmm2
    vpaddq  %xmm2, %xmm1, %xmm1   /* xmm1 = [r8, r8] */
    
    vpaddq  %xmm1, %xmm0, %xmm0   /* xmm0 = [r8+a0, r8+a0+a1] */

    /* Store results to out[rdx]
       out[0] = low lane of xmm0
       out[1] = high lane of xmm0
    */
    vmovq   %xmm0, (%rdx)          /* Store low 64 bits */
    vpermilpd $0x01, %xmm0, %xmm1  /* xmm1 = [high, low] -> [r8+a0+a1, r8+a0] */
    vmovq   %xmm1, 8(%rdx)         /* Store high 64 bits */

    /* Update running sum r8 to be out[1] = r8 + a0 + a1
       out[1] is the high lane of xmm0, which is now in low lane of xmm1.
    */
    vmovq   %xmm1, %r8             /* r8 = new running sum */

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
