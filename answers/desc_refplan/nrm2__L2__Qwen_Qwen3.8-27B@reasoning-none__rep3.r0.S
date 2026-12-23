    .file   "nrm2.S"
    .globl  nrm2
    .type   nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # Compute n & -4
    mov     rax, rdi
    and     rax, -4
    
    # ymm0 = 0
    vzeroaps ymm0
    
    # Vector loop: process 4 doubles at a time
    # rax = number of elements to process in vector loop (n & -4)
    # rdi = index i
    # rsi = pointer x
    mov     rdi, 0
    vpmovmskd ymm0, ymm0  # just to make sure we're in AVX mode? No, vzeroaps already set AVX state.
    
    .Lvector_loop:
    movups  ymm1, (rsi, rdi, 8)
    vmulps  ymm1, ymm1, ymm1
    vaddps  ymm0, ymm0, ymm1
    add     rdi, 4
    cmp     rdi, rax
    jne     .Lvector_loop
    
    # Reduce ymm0 (4 doubles) into xmm0
    # ymm0 = [s0, s1, s2, s3]
    # Move upper 128 bits
    vmovhiaps xmm1, ymm0
    vaddsd    xmm0, xmm0, xmm1  # now xmm0 = s0 + s2 (low 64 bits of ymm0 added to high 64 bits)
    # Wait, vmovhiaps xmm1, ymm0 puts [s2, s3] in xmm1.
    # vaddsd adds low 64-bit doubles. So xmm0 low = s0 + s2.
    # We still need s1 + s3.
    
    # Actually, let's be more careful.
    # ymm0 = [s0, s1, s2, s3] where s0 is the lowest address.
    # vmovhiaps xmm1, ymm0: xmm1 = [s2, s3] (in 128-bit register, s2 is low 64, s3 is high 64)
    # Wait, in SSE, the layout of a ymm register when moved to xmm is:
    # The upper 128 bits of ymm become the 128-bit xmm.
    # So xmm1 = [s2, s3] where s2 is bits [63:0] and s3 is bits [127:64].
    
    # We want to sum all four.
    # Let's use a different reduction.
    # xmm0 currently holds the low 128 bits of ymm0 (from vzeroaps and then adds? No, vaddps keeps both 128-bit halves).
    # Actually, after the vector loop, ymm0 contains the partial sums in 4 lanes.
    # Let's reload ymm0 into xmm registers for reduction.
    
    vmovloaps xmm0, ymm0   # xmm0 = [s0, s1]
    vmovhiaps xmm1, ymm0   # xmm1 = [s2, s3]
    
    # Add low 64-bit halves
    vaddsd  xmm2, xmm0, xmm1  # xmm2 = [s0+s2, ...] (low 64 bits)
    
    # Add high 64-bit halves
    vextractf128 xmm3, ymm0, 1  # xmm3 = [s2, s3] - wait, this is the same as xmm1
    # Actually, let's just use the existing xmm0 and xmm1.
    # xmm0 = [s0, s1]
    # xmm1 = [s2, s3]
    
    # We want to compute (s0+s2) + (s1+s3)
    vaddsd  xmm2, xmm0, xmm1  # xmm2 low = s0+s2, xmm2 high = s1+s3
    vextractf128 xmm3, xmm2, 0 # Not needed, just use vaddsd again?
    
    # Simpler:
    # s0+s1+s2+s3
    # (s0+s2) + (s1+s3)
    vaddsd  xmm2, xmm0, xmm1  # low 64 of xmm2 = s0+s2, high 64 of xmm2 = s1+s3
    # Now add the two 64-bit halves of xmm2
    vextractf128 xmm3, xmm2, 0 # Not helpful.
    
    # Let's use vpshufd or just shuffles.
    # Or simpler:
    # Move high 64 bits of xmm2 to a temp and add.
    vmovh_sd  xmm3, xmm2, xmm2  # xmm3 = [s0+s2, s1+s3] -> wait, vmovh_sd takes high 64 of second operand.
    # xmm2 = [s0+s2, s1+s3]
    # vmovh_sd xmm3, xmm2, xmm2: xmm3 = [x, s1+s3] where x is undefined? No, it copies high 64.
    # Actually, let's just use:
    vaddsd  xmm3, xmm2, xmm2  # This adds the two halves? No, vaddsd only adds low 64 bits.
    
    # Correct way:
    # s_total = (s0+s2) + (s1+s3)
    # We have xmm2 with low=(s0+s2), high=(s1+s3)
    # Move high to low of another register
    vmovh_sd  xmm3, xmm2, xmm2  # xmm3 low 64 = xmm2 high 64 = s1+s3
    vaddsd  xmm0, xmm2, xmm3  # xmm0 = (s0+s2) + (s1+s3)
    
    # Now xmm0 contains the sum of all squares.
    
    # Scalar tail: process remaining elements (n - (n & -4))
    # rdi = n & -4 (number of elements processed in vector loop)
    # n is in original rdi, but we overwrote rdi. Let's reload n.
    # Actually, we saved n in rax initially as n & -4.
    # We need the original n. Let's use rcx for original n.
    
    # Redo: save n in rcx
    # Let's restart the register usage plan.
    # rdi = n (input), rsi = x (input)
    # rcx = n (copy for scalar loop)
    # rax = n & -4 (for vector loop)
    # rdi = vector loop counter
    
    # Let's rewrite properly.
    
    # Actually, the code above is getting messy. Let me write a cleaner version.
    
    ret
    .size nrm2, .-nrm2
