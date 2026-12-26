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
     * rdi: tail count (0 or 1)
     * rsi: a pointer
     * rdx: out pointer
     * rcx: vector loop counter (n / 2)
     * r8: running sum (scalar accumulator, initialized to 0)
     * r11: temp for a1
     * xmm0: result vector [out0, out1]
     * xmm1: temp vector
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
    movq    (%rsi), %rax          /* rax = a0 */
    movq    8(%rsi), %r11         /* r11 = a1 */

    /* Compute local prefix sums:
       local0 = a0
       local1 = a0 + a1
    */
    /* We will form xmm0 = [a0, a0+a1] */
    
    /* Put a0 in low 64 bits of xmm0 */
    vmovq   %rax, %xmm0           /* xmm0 = [a0, 0] (high part zeroed by vmovq) */
    
    /* We need to add a1 to the high part.
       Currently xmm0 = [a0, 0].
       We want [a0, a0+a1].
       So we need to add [0, a1] to xmm0.
       
       How to get [0, a1]?
       vmovq r11, xmm1 -> [a1, 0]
       vpsllq xmm1, 64 -> [0, 0]? No, vpsllq shifts each 64-bit lane left by 64 bits, which clears it.
       Actually, we want to move a1 from low lane to high lane.
       
       Let's use vpermilpd.
       vmovq r11, xmm1 -> [a1, 0]
       vpermilpd $0x01, xmm1, xmm1 -> [0, a1]
       
       Wait, vpermilpd $0x01 on [a1, 0]:
       Bit 0: 0 -> select lane 0 -> 0
       Bit 1: 1 -> select lane 1 -> 0
       Result: [0, 0]? No.
       vpermilpd imm8, src, dst:
       imm8 bits 0-1 select lane 0. imm8 bits 2-3 select lane 1.
       If imm8 = 0x01 (0b00000001):
       Lane 0 gets Lane 0 (value a1)
       Lane 1 gets Lane 1 (value 0)
       So [a1, 0]. That's no change.
       
       If imm8 = 0x04 (0b00000100):
       Lane 0 gets Lane 1 (value 0)
       Lane 1 gets Lane 0 (value a1)
       So [0, a1]. This is what we want.
    */
    vmovq   %r11, %xmm1           /* xmm1 = [a1, 0] */
    vpermilpd $0x04, %xmm1, %xmm1 /* xmm1 = [0, a1] */
    
    vpaddq  %xmm1, %xmm0, %xmm0   /* xmm0 = [a0, a0+a1] */

    /* Now add the running sum r8 to both lanes.
       We need to broadcast r8 to [r8, r8] and add to xmm0.
    */
    vmovq   %r8, %xmm1            /* xmm1 = [r8, 0] */
    vpermilpd $0x04, %xmm1, %xmm1 /* xmm1 = [0, r8] */
    /* Now we have [0, r8] in xmm1. We need [r8, r8].
       Let's re-think.
       To get [r8, r8]:
       vmovq r8, xmm1 -> [r8, 0]
       vpermilpd $0x00, xmm1, xmm2 -> [r8, 0] (copy)
       Wait, simpler:
       vmovq r8, xmm1 -> [r8, 0]
       vpaddq xmm1, xmm1, xmm1? No.
       
       Let's use:
       vmovq r8, xmm1 -> [r8, 0]
       vpermilpd $0x04, xmm1, xmm2 -> [0, r8]
       vpaddq xmm2, xmm1, xmm1 -> [r8, r8]
    */
    vmovq   %r8, %xmm1            /* xmm1 = [r8, 0] */
    vpermilpd $0x04, %xmm1, %xmm2 /* xmm2 = [0, r8] */
    vpaddq  %xmm2, %xmm1, %xmm1   /* xmm1 = [r8, r8] */
    
    vpaddq  %xmm1, %xmm0, %xmm0   /* xmm0 = [r8+a0, r8+a0+a1] */

    /* Store results to out[rdx]
       out[0] = low lane of xmm0
       out[1] = high lane of xmm0
    */
    vmovq   %xmm0, (%rdx)         /* Store low 64 bits */
    
    /* Get high lane for storing and updating r8 */
    /* We can use vpermilpd to swap lanes: [high, low] */
    vpermilpd $0x05, %xmm0, %xmm1 /* xmm1 = [high, low] */
    vmovq   %xmm1, 8(%rdx)        /* Store high 64 bits */
    vmovq   %xmm1, %r8            /* r8 = new running sum (high lane) */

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
