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
     * rdi: n (will be used for tail count after division, or we can use another reg)
     * rsi: a pointer
     * rdx: out pointer
     * rcx: loop counter for vector part (n / 2)
     * r8: running sum (scalar)
     * r9: temporary for scalar tail
     * xmm0: temp for shifted value
     * xmm1: temp for loaded value
     * xmm2: temp for broadcasted sum
     */

    /*
     * Save callee-saved registers if we use any.
     * We are using r8, r9, rcx, rdi, rsi, rdx which are all caller-saved.
     * So no push/pop needed for GPRs.
     * We don't use any callee-saved GPRs like rbx, rbp, r12-r15.
     */

    /*
     * Initialize running sum to 0
     */
    xorq    %r8, %r8

    /*
     * Calculate number of 2-element blocks (SSE2 128-bit chunks)
     * n is in rdi
     */
    movq    %rdi, %rcx      /* rcx = n */
    shrq    $1, %rcx        /* rcx = n / 2 */
    andq    $1, %rdi        /* rdi = n % 2 (tail count) */

    /*
     * Vector loop for 2 elements at a time
     */
    .Lvec_loop:
    cmpq    $0, %rcx
    je      .Lscalar_start  /* jump if no more vector elements */

    /*
     * Load 2 long (128 bits) from a[si]
     */
    vmovq   (%rsi), %xmm1   /* load low 64 bits of a[0], a[1] into xmm1? No, vmovq loads 64 bits.
                               We need to load 128 bits. Use vmovdqa or vmovq twice?
                               Actually, vmovq (%rsi), %xmm1 loads only the low 64 bits, leaving the high 64 bits undefined?
                               In SSE, vmovq loads 64-bit. To load 128-bit aligned, use vmovdqa.
                               Since alignment isn't guaranteed, use vmovupd or vmovq twice?
                               Let's use vmovq to load into xmm0 and xmm1 separately? No, we want them in one register.
                               Better: vmovq (%rsi), %xmm0
                                       vmovq 8(%rsi), %xmm1
                               Then we have a0 in xmm0, a1 in xmm1.
                               But we want to do prefix sum: [a0, a0+a1].
                               Let's load a0 into xmm1, a1 into xmm2?
                               
                               Revised load strategy:
                               vmovq (%rsi), %xmm1  -> xmm1 = a0
                               vmovq 8(%rsi), %xmm2 -> xmm2 = a1
                               
                               We want xmm_result = [a0, a0+a1]
                               
                               Step 1: Add a0 to a1? No, we want [a0, a0+a1].
                               Let's set up:
                               xmm1 = a0
                               xmm2 = a1
                               
                               We can create a vector [0, a0] and add it to [a0, a1]?
                               [a0, a1] + [0, a0] = [a0, a1+a0]. This is correct.
                               
                               How to get [0, a0]?
                               We have a0 in xmm1.
                               We can use vpermilpd or shifts.
                               vpermilpd xmm0, xmm1, 0b0100? 
                               vpermilpd permutes 64-bit lanes.
                               If xmm1 = [a0, junk] (high 64 bits undefined), we can't just permute.
                               We loaded only low 64 bits.
                               
                               Let's use a cleaner approach:
                               Load a0 into xmm1 (low), high is undefined.
                               Load a1 into xmm2 (low), high is undefined.
                               
                               We need [a0, a0+a1].
                               
                               Option:
                               1. vmovq (%rsi), %xmm1  ; xmm1 = a0 (low), high undefined
                               2. vmovq 8(%rsi), %xmm2 ; xmm2 = a1 (low), high undefined
                               3. We want to add a0 to a1. 
                                  vmovq %xmm1, %xmm0   ; xmm0 = a0 (low), high undefined
                                  vpsrlq $64, %xmm0    ; xmm0 = [0, 0] ? No, shifting a0 right by 64 makes it 0? 
                                                         If a0 is 64-bit, vpsrlq $64 makes the whole register 0? No, it shifts each 64-bit lane.
                                                         If lane 0 is a0, lane 1 is undefined. Shifting both by 64 makes them 0? 
                                                         Actually, if we just want 0 in the low 64 bits, we can xor.
                                  
                               Let's try:
                               1. vmovq (%rsi), %xmm1  ; a0 in low 64
                               2. vmovq 8(%rsi), %xmm2 ; a1 in low 64
                               3. vpxor %xmm0, %xmm0   ; xmm0 = 0
                               4. vmovq %xmm1, %xmm0   ; xmm0 = a0 in low 64, high still 0? 
                                                          vmovq moves only low 64, leaves high 64 of destination? 
                                                          According to Intel SDM: "Moves a 64-bit value from the second operand to the first operand. The upper 64 bits of the first operand are not modified." 
                                                          So if xmm0 was 0, high 64 remains 0. So xmm0 = [a0, 0].
                               5. vpaddd? No, vpaddq.
                                  vpaddq %xmm1, %xmm2   ; xmm2 = a1 + a0 (low 64). High 64 is a1_high + 0? 
                                                          xmm2 was [a1, undefined]. 
                                                          vmovq 8(%rsi) sets low 64 to a1. High 64 is undefined.
                                                          We should have zeroed xmm2 first or used a clean register.
                                  
                               Let's be careful with uninitialized high bits.
                               
                               Corrected Load & Compute:
                               1. vmovq (%rsi), %xmm1  ; xmm1 = [a0, ?]
                               2. vmovq 8(%rsi), %xmm2 ; xmm2 = [a1, ?]
                               3. vpxor %xmm0, %xmm0   ; xmm0 = [0, 0]
                               4. vmovq %xmm1, %xmm0   ; xmm0 = [a0, 0] (since xmm0 was 0)
                               5. vpaddq %xmm0, %xmm2  ; xmm2 = [a1+a0, ?+0]. High bits might be garbage + 0. 
                                                          But we only care about the low 64 bits for the result? 
                                                          We will store the whole 128-bit? No, we only need to store two 64-bit values.
                                                          But if we use vmovq to store, we only store low 64.
                                                          We need to produce [a0, a0+a1] in a register to add the running sum.
                                  
                               Let's put [a0, a0+a1] into xmm1.
                               Currently:
                               xmm1 = [a0, ?]
                               xmm2 = [a1+a0, ?]
                               
                               We want xmm1 = [a0, a0+a1].
                               We can move the low 64 of xmm2 into the high 64 of xmm1?
                               There is no direct "move low 64 to high 64" without temp.
                               
                               Alternative:
                               1. vmovq (%rsi), %xmm1   ; a0
                               2. vmovq 8(%rsi), %xmm2  ; a1
                               3. vmovq %xmm1, %xmm0    ; xmm0 = a0 (low), xmm0 high was garbage? 
                                                          We didn't zero xmm0. 
                                                          Let's zero xmm0 first.
                               4. vpxor %xmm0, %xmm0    ; xmm0 = 0
                               5. vmovq %xmm1, %xmm0    ; xmm0 = [a0, 0]
                               6. vpaddq %xmm0, %xmm2   ; xmm2 = [a1+a0, ?]
                               7. Now we have a0 in xmm1 (low), a0+a1 in xmm2 (low).
                               8. We need [a0, a0+a1].
                               9. We can use vextracti128? No.
                                  Use vpermq? 
                                  In 256-bit mode, we can use ymm registers and vpermq.
                                  But we are using SSE2.
                                  
                               Let's use a 256-bit register (ymm) to make shuffles easier?
                               The prompt allows SSE2, AVX, AVX2.
                               Using ymm registers with SSE2 instructions is fine, but shuffling 128-bit parts might be easier with AVX.
                               
                               Let's switch to AVX instructions for better shuffling, but keep the logic.
                               Or stick to SSE2 and use a temp register.
                               
                               SSE2 approach for combining:
                               We have a0 in xmm1 (low 64), a0+a1 in xmm2 (low 64).
                               We want xmm1 to hold [a0, a0+a1].
                               1. vmovq %xmm2, %xmm0   ; xmm0 = [a0+a1, ?]
                               2. vpsllq $64, %xmm0   ; xmm0 = [0, a0+a1] (assuming high 64 was 0 or doesn't matter if we only use low? 
                                                          vpsllq shifts each 64-bit lane.
                                                          If xmm0 = [a0+a1, junk], shifting by 64 gives [0, 0]. That's not what we want.
                                                          We want [0, a0+a1].
                                                          So we need to shift the low 64 to the high 64.
                                                          There is no such instruction in SSE2.
                                  
                               Okay, let's use AVX's `vpshufb` or `vpermpd`?
                               `vpermpd` permutes 64-bit elements in a 128-bit register.
                               `vpermpd xmm0, xmm1, imm8`
                               If xmm1 = [a0, junk], we can't just permute to get [a0, a0+a1] because a0+a1 is in xmm2.
                               
                               We need to merge xmm1 (low) and xmm2 (low) into one xmm.
                               `vinsertf128`? Only for 256-bit.
                               
                               Let's use a general purpose register to hold the high part?
                               1. vmovq %xmm2, %r9       ; r9 = a0+a1
                               2. vmovq %r9, 8(%rsi)    ; Wait, we are writing to out, not a.
                               
                               Let's re-evaluate the whole loop with GP registers for data?
                               No, SSE is faster.
                               
                               How to get [a0, a0+a1] in xmm1?
                               1. vmovq (%rsi), %xmm1   ; a0
                               2. vmovq 8(%rsi), %xmm2 ; a1
                               3. vpxor %xmm0, %xmm0
                               4. vmovq %xmm1, %xmm0   ; xmm0 = [a0, 0]
                               5. vpaddq %xmm0, %xmm2  ; xmm2 = [a0+a1, 0] (if we zeroed xmm2 high? 
                                                          vmovq 8(%rsi) sets low 64. High is undefined.
                                                          So xmm2 = [a1, undefined].
                                                          vpaddq adds lane-wise.
                                                          Lane 0: a1 + a0 = a0+a1.
                                                          Lane 1: undefined + 0 = undefined.
                                                          So xmm2 = [a0+a1, undefined].)
                               6. Now we want xmm1 = [a0, a0+a1].
                               7. vmovq %xmm2, %r9     ; r9 = a0+a1
                               8. vpxor %xmm0, %xmm0   ; xmm0 = 0
                               9. vmovq %r9, %xmm0     ; xmm0 = [a0+a1, 0]
                               10. vpermilpd %xmm0, %xmm0, 0x01 ; Swap lanes? 
                                   vpermilpd xmm0, xmm0, 0x01 swaps lane 0 and 1.
                                   So xmm0 = [0, a0+a1].
                               11. vpaddq %xmm1, %xmm0  ; xmm0 = [a0, a0+a1]. 
                                   xmm1 = [a0, undefined]. 
                                   Lane 0: a0 + 0 = a0.
                                   Lane 1: undefined + (a0+a1) = undefined + a0+a1.
                                   We don't care about the undefined part of xmm1's high lane because we are adding it to 0? 
                                   Wait, xmm1's high lane is undefined. 
                                   So xmm0's high lane will be garbage.
                                   We need to zero the high lane of xmm1 first.
                                   
                               Revised:
                               1. vmovq (%rsi), %xmm1   ; a0 in low
                               2. vpxor %xmm0, %xmm0    ; 0
                               3. vmovq %xmm1, %xmm0    ; xmm0 = [a0, 0]
                               4. vmovq 8(%rsi), %xmm2  ; a1 in low, high undefined
                               5. vpaddq %xmm0, %xmm2   ; xmm2 = [a0+a1, undefined]
                               6. vmovq %xmm2, %r9      ; r9 = a0+a1
                               7. vpxor %xmm0, %xmm0    ; xmm0 = 0
                               8. vmovq %r9, %xmm0      ; xmm0 = [a0+a1, 0]
                               9. vpermilpd %xmm0, %xmm0, 0x01 ; xmm0 = [0, a0+a1]
                               10. vpxor %xmm1, %xmm1   ; Clear xmm1? No, we need a0 in it.
                                   We need to clear the high 64 bits of xmm1.
                                   vpsrlq $64, %xmm1     ; xmm1 = [0, 0] if we shift a0 right by 64? 
                                                         a0 is in low 64. Shifting right by 64 moves it to high 64? 
                                                         No, vpsrlq shifts each 64-bit lane independently.
                                                         Lane 0: a0 >> 64 = 0.
                                                         Lane 1: undefined >> 64 = 0.
                                                         So xmm1 = [0, 0]. We lost a0.
                                   
                               Okay, keep a copy of a0.
                               1. vmovq (%rsi), %xmm1   ; a0
                               2. vmovq %xmm1, %r9      ; r9 = a0
                               3. vmovq 8(%rsi), %xmm2  ; a1
                               4. vpxor %xmm0, %xmm0
                               5. vmovq %xmm1, %xmm0    ; xmm0 = [a0, 0]
                               6. vpaddq %xmm0, %xmm2   ; xmm2 = [a0+a1, undefined]
                               7. vmovq %xmm2, %r10     ; r10 = a0+a1 (using r10)
                               8. vpxor %xmm1, %xmm1    ; xmm1 = 0? No, we need to rebuild.
                               9. vpxor %xmm1, %xmm1    ; xmm1 = 0
                               10. vmovq %r9, %xmm1     ; xmm1 = [a0, 0]
                               11. vpxor %xmm2, %xmm2   ; xmm2 = 0
                               12. vmovq %r10, %xmm2    ; xmm2 = [a0+a1, 0]
                               13. vpermilpd %xmm2, %xmm2, 0x01 ; xmm2 = [0, a0+a1]
                               14. vpaddq %xmm2, %xmm1  ; xmm1 = [a0, a0+a1]
                               
                               Now xmm1 holds the local prefix sums [a0, a0+a1].
                               
                               Now add the running sum (r8) to both.
                               15. vmovq %r8, %xmm0      ; xmm0 = [r8, 0]
                               16. vpermilpd %xmm0, %xmm0, 0x01 ; xmm0 = [0, r8]
                               17. vpaddq %xmm0, %xmm1   ; xmm1 = [a0+r8, a0+a1+r8]
                                   Wait, we want [r8+a0, r8+a0+a1].
                                   Lane 0: a0 + 0 = a0. We need a0 + r8.
                                   Lane 1: a0+a1 + r8 = a0+a1+r8. This is correct.
                                   So we should add [r8, r8].
                                   
                               15. vmovq %r8, %xmm0      ; xmm0 = [r8, 0]
                               16. vpaddq %xmm0, %xmm0    ; xmm0 = [2*r8, 0] ? No.
                                   We want to broadcast r8.
                                   vmovq puts r8 in low 64.
                                   vpermilpd %xmm0, %xmm0, 0x01 makes it [0, r8].
                                   vpaddq %xmm0, %xmm0 makes it [r8, r8].
                                   Yes!
                               17. vpaddq %xmm0, %xmm1   ; xmm1 = [a0+r8, a0+a1+r8]
                               
                               Now store xmm1 to out.
                               18. vmovq %xmm1, (%rsi)     ; out[0] = r8+a0
                               19. vpermilpd %xmm1, %xmm1, 0x01 ; xmm1 = [a0+a1+r8, a0+r8]
                               20. vmovq %xmm1, 8(%rsi)    ; out[1] = r8+a0+a1
                               
                               Update running sum r8 to be out[1].
                               21. vmovq %xmm1, %r8        ; r8 = a0+a1+r8 (low 64 of xmm1 after permute is high 64 of original)
                                   Wait, after vpermilpd 0x01, lane 0 is old lane 1 (a0+a1+r8), lane 1 is old lane 0.
                                   vmovq %xmm1, %r8 moves low 64 of xmm1 to r8.
                                   So r8 = a0+a1+r8. Correct.
                               
                               22. addq $16, %rsi
                               23. addq $16, %rsi? No, addq $16, %rsi for out, and addq $16, %rsi? 
                                   We used rsi for a? No, rsi is a, rdx is out.
                                   22. addq $16, %rsi
                                   23. addq $16, %rdx
                               24. decq %rcx
                               25. jmp .Lvec_loop
        */
.Lvec_loop:
    cmpq    $0, %rcx
    je      .Lscalar_start

    /* Load a0, a1 */
    vmovq   (%rsi), %xmm1       /* xmm1 = a0 (low), high undefined */
    vmovq   %xmm1, %r9          /* r9 = a0 */
    vmovq   8(%rsi), %xmm2      /* xmm2 = a1 (low), high undefined */
    
    /* Compute a0 + a1 */
    vpxor   %xmm0, %xmm0
    vmovq   %xmm1, %xmm0        /* xmm0 = [a0, 0] */
    vpaddq  %xmm0, %xmm2        /* xmm2 = [a0+a1, undefined] */
    vmovq   %xmm2, %r10         /* r10 = a0+a1 */
    
    /* Construct [a0, a0+a1] in xmm1 */
    vpxor   %xmm1, %xmm1        /* xmm1 = 0 */
    vmovq   %r9, %xmm1          /* xmm1 = [a0, 0] */
    vpxor   %xmm2, %xmm2        /* xmm2 = 0 */
    vmovq   %r10, %xmm2         /* xmm2 = [a0+a1, 0] */
    vpermilpd %xmm2, %xmm2, 0x01 /* xmm2 = [0, a0+a1] */
    vpaddq  %xmm2, %xmm1        /* xmm1 = [a0, a0+a1] */
    
    /* Broadcast r8 and add */
    vmovq   %r8, %xmm0          /* xmm0 = [r8, 0] */
    vpermilpd %xmm0, %xmm0, 0x01 /* xmm0 = [0, r8] */
    vpaddq  %xmm0, %xmm0        /* xmm0 = [r8, r8] */
    vpaddq  %xmm0, %xmm1        /* xmm1 = [a0+r8, a0+a1+r8] */
    
    /* Store to out */
    vmovq   %xmm1, (%rdx)       /* out[0] */
    vpermilpd %xmm1, %xmm1, 0x01 /* xmm1 = [a0+a1+r8, a0+r8] */
    vmovq   %xmm1, 8(%rdx)      /* out[1] */
    
    /* Update r8 */
    vmovq   %xmm1, %r8          /* r8 = a0+a1+r8 */
    
    /* Advance pointers and loop counter */
    addq    $16, %rsi
    addq    $16, %rdx
    decq    %rcx
    jmp     .Lvec_loop

.Lscalar_start:
    /*
     * Scalar tail loop for remaining 1 element (since n%2 is 0 or 1)
     * rdi holds the tail count (0 or 1)
     */
    testq   %rdi, %rdi
    je      .Ldone

    /*
     * Process one element
     */
    movq    (%rsi), %r9
    addq    %r9, %r8
    movq    %r8, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi

.Ldone:
    vzeroupper
    ret
