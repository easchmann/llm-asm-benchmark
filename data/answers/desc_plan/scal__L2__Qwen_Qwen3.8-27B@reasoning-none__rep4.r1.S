    .text
    .globl scal
    .type scal, @function

scal:
    # System V AMD64 ABI:
    #   %rdi = n
    #   %xmm0 = a
    #   %rsi = x

    # Use %rdi as loop counter, %rsi as base pointer

    # Broadcast a from xmm0 to ymm0
    # vmovddup with ymm size duplicates low 64 bits of xmm source to fill ymm
    # The source is %xmm0 (128-bit), but we need to specify it correctly.
    # For AVX, to broadcast a scalar double from xmm0 to ymm0:
    # vmovddup %xmm0, %ymm0 should work, but the assembler may want
    # the source to be explicitly 128-bit. Let's use vmovddup with %xmm0.
    # Actually, in AT&T syntax, vmovddup %xmm0, %ymm0 is valid.
    
    # Alternative: vinsertf128 or vmovd. But vmovddup is cleanest.
    # The error "operand size mismatch" suggests we need to be explicit.
    # Let's try: vmovddup %xmm0, %ymm0
    # If that fails, we can do:
    #   vmovd %xmm0, %ymm0  (moves 64 bits) - no, that only fills low 64
    #   then vmovddup %ymm0, %ymm0 - no, that's different
    
    # The correct instruction to broadcast the low double of xmm0 to ymm0 is:
    # vmovddup %xmm0, %ymm0
    # In some assemblers, this requires the source to be a 128-bit register,
    # which %xmm0 is. The destination is 256-bit %ymm0. This should be fine.
    # Let me check if the issue is with the 3-operand vs 2-operand form.
    # vmovddup is a 2-operand instruction: dst, src
    # The error might be that gas doesn't like mixing sizes. Let me use
    # an explicit 256-bit form or a different approach.
    
    # Safe approach: 
    #   vextractf128 %ymm0, %ymm0, 0  (no, we don't have ymm0 yet)
    #   Let's just use vmovddup %xmm0, %ymm0 and see.
    # Actually, the GNU assembler documentation says for vmovddup:
    #   vmovddup m128, xmm/mem
    #   vmovddup xmm/mem, xmm
    #   vmovddup m256, ymm
    #   vmovddup xmm/mem, ymm
    # So vmovddup %xmm0, %ymm0 should be valid.
    
    # The error "operand size mismatch" at line 42 is exactly this instruction.
    # Let me try a different approach to broadcast:
    #   Use vinsertf128 to copy xmm0 to both halves of ymm0? No, vinsertf128
    #   copies a 128-bit source into a 256-bit destination.
    #   Step 1: vinsertf128 $0, %xmm0, %xmm0, %ymm0  # ymm0 = [xmm0, xmm0]
    #   But we need each 64-bit half to be a, not just [a, garbage, a, garbage]
    #   Actually, xmm0 has a in the low 64 bits and 0 in the high 64 bits.
    #   vinsertf128 would give us [a, 0, a, 0] in ymm0. That's not right.
    
    # Better approach:
    #   vmovd %xmm0, %ymm0  # moves 64 bits from xmm0 to low 64 of ymm0
    #   then vextractf128 ... no
    
    # Simplest fix: use 128-bit vmovddup then expand? No.
    
    # Let me just use the 256-bit form with a memory operand or ensure
    # the assembler accepts it. The issue might be that gas wants
    # %xmm0 to be treated as a 128-bit register but the destination is 256-bit.
    # This IS the correct form though.
    
    # Workaround: use vmulpd with a broadcast? Or:
    #   vmovsd %xmm0, %xmm1
    #   vshufpd $0, %xmm1, %xmm1, %xmm1  # duplicate low double in xmm1
    #   vinsertf128 $0, %xmm1, %xmm1, %ymm0  # still not fully broadcast
    
    # OK, let me try the most straightforward alternative:
    # Just use 128-bit SSE2 for the broadcast and then widen?
    # No, let's stick with AVX but use a different instruction sequence:
    #   vmovd  %xmm0, %ymm0      # ymm0[63:0] = a, rest = 0
    #   vinsertf128 $0, %ymm0, %ymm0, %ymm0  # No, this doesn't work either
    
    # Actually, the cleanest way in AVX to broadcast a scalar double is:
    #   vbroadcastsd %xmm0, %ymm0
    # Let me use that instead!
    vbroadcastsd %xmm0, %ymm0   # ymm0 = [a, a, a, a]

    # Check if n < 8
    cmp $8, %rdi
    jl  .Ltail

    # Vector loop: process 8 doubles at a time
.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1   # ymm1 = ymm1 * ymm0
    vmovupd %ymm1, (%rsi)
    add $64, %rsi
    sub $8, %rdi
    cmp $8, %rdi
    jge .Lvector_loop

.Ltail:
    # Handle remaining 0 to 7 elements with scalar operations
    cmp $0, %rdi
    jle .Lend

.Lscalar_loop:
    vmovsd (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1   # xmm1 = xmm1 * a
    vmovsd %xmm1, (%rsi)
    add $8, %rsi
    dec %rdi
    jg .Lscalar_loop

.Lend:
    ret

    .size scal, .-scal
