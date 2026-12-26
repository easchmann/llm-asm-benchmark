    .globl nrm2
    .type nrm2, @function

nrm2:
    # n in rdi, x in rsi
    # Result in xmm0
    
    movq    %rdi, %rcx        # rcx = n
    # rsi = x pointer
    
    # Zero accumulator
    vpxor   %xmm0, %xmm0, %xmm0
    vpxor   %xmm1, %xmm1, %xmm1
    vpxor   %xmm2, %xmm2, %xmm2
    vpxor   %xmm3, %xmm3, %xmm3
    
    # We'll accumulate four partial sums in xmm0-xmm3 (one per lane)
    # Then add them up at the end.
    
    # Actually, simpler: use ymm accumulator and reduce at the end.
    
    vpxor   %ymm0, %ymm0, %ymm0   # ymm0 = [0,0,0,0]
    
    # Vector loop
    cmpq    $4, %rcx
    jb      .Ltail_only
    
    # rax = n & ~3
    movq    %rcx, %rax
    andq    $-4, %rax
    
    xorl    %edx, %edx            # offset = 0
    
.Lvec_loop:
    vmovupd (%rsi, %rdx, 8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rdx             # 4 doubles * 8 bytes = 32
    cmpq    %rax, %rdx
    jl      .Lvec_loop
    
    # Reduce ymm0 to scalar
    # ymm0 = [a, b, c, d]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0   # xmm0 = [a+c, b+d]
    
    # Now reduce [p, q] to p+q
    # Use: extract upper double via general register
    # Move upper 64 bits: use a shift trick
    # vpermilps operates on 32-bit lanes. 
    # xmm0 = [p, q] as doubles = 4 32-bit words: p_lo, p_hi, q_lo, q_hi
    # We want to create a register with just q (upper 64 bits) in the low position.
    
    # Method: use vshufps to select words 2 and 3 (the q parts)
    # But we need to handle the fact that we want them in positions 0,1.
    
    # Simpler: just use scalar arithmetic.
    # Store xmm0 to a local temp? No stack frame.
    
    # Use a general register:
    # Extract lower 64 of xmm0 into rax
    movq    %xmm0, %rax           # rax = p (lower double)
    # Extract upper 64 of xmm0
    # Need to get the upper 64 bits.
    # Use: vextractf128 won't work on xmm.
    # Use: movapd to another xmm, then extract.
    
    # Let me use this approach:
    # xmm1 = upper 64 bits of xmm0, placed in low 64 bits.
    # 
    # vpermilps with imm8 = 0b10101010 (0xAA) selects lanes 2,0,2,0 -- not quite.
    # 
    # For getting upper double of a 128-bit register into the lower double:
    #   We can use: vpermilps %xmm0, %xmm0, %xmm0 with a mask that brings
    #   words 2,3 to positions 0,1.
    #   Mask: we want [word2, word3, word2, word3] or [word2, word3, 0, 0].
    #   vpermilps mask bits: [src0, src1, src2, src3] for each 32-bit lane.
    #   We want lane0 = word2, lane1 = word3, lane2 = anything, lane3 = anything.
    #   So mask = 0b11_01_10_10 = 0xD A? Let me compute:
    #   lane0: src = 2 -> 0b10
    #   lane1: src = 3 -> 0b11
    #   lane2: src = 2 -> 0b10
    #   lane3: src = 3 -> 0b11
    #   mask = 0b1110_1110 = 0xEE
    #   vpermilps $0xEE, %xmm0, %xmm0, %xmm0
    #   This gives: [word2, word3, word2, word3] = [q, q]
    #   Then vaddsd with the original... but we overwrote xmm0.
    
    # Let me use xmm1 for this.
    vmovapd %xmm0, %xmm1
    vpermilps $0xEE, %xmm1, %xmm1, %xmm1   # xmm1 = [q, q]
    # But we also need p. We have xmm0 = [p, q] still? No, we moved it to xmm1 and permuted.
    # xmm0 is still [p, q].
    
    # Hmm, this is getting messy. Let me just use the simplest possible method:
    # Store to stack is not ideal. Let me use a different reduction.
    
    # FINAL SIMPLE APPROACH: Don't use vector reduction. Just extract all 4 
    # and add scalars.
    
    # But we're already past that point in my code flow. Let me just restart.
    
    vzeroupper
    # I'll write the clean version below.
    
    ret

# Clean implementation:

nrm2:
    movq    %rdi, %rcx        # n
    # rsi = x
    
    vpxor   %ymm0, %ymm0, %ymm0
    
    cmpq    $4, %rcx
    jb      .Lonly_scalar
    
    movq    %rcx, %rax
    andq    $-4, %rax
    xorl    %edx, %edx
    
.Lvec:
    vmovupd (%rsi, %rdx, 8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rdx
    cmpq    %rax, %rdx
    jl      .Lvec
    
    # Reduce ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    
    # xmm0 = [p, q], need p+q
    # Use vaddsd with extracted upper
    # Get upper 64 bits of xmm0:
    # Use: movhpd to a scalar? 
    # Let me just do: 
    #   xmm1 = upper 64 of xmm0 (as a double in low position)
    
    # Simplest correct way: use two scalar extractions
    # Actually, let's just handle the tail scalar loop and do the final sqrt,
    # and for the 2-double reduction, use:
    
    # vextractf128 doesn't apply. Let me use:
    #   Move xmm0 to ymm1 with vinsertf128 $1
    #   Then extract upper 128 of ymm1 which is xmm0
    #   That's circular.
    
    # OK, truly simplest: just add them using a scalar op with a general reg.
    # Store the two doubles using movapd to a local variable? No, avoid stack.
    
    # Use: movsd to rax and rbx? movsd only moves 64 bits.
    #   movsd %xmm0, %rax     -- not valid, movsd is memory only.
    
    # OK, I'll use this trick:
    #   The sum p+q can be computed as:
    #   vhaddpd %xmm0, %xmm0, %xmm0 gives [p+q, p+q] for 128-bit
    #   But vhaddpd is SSE3. The problem allows SSE2+. SSE3 is virtually universal.
    #   Let me use it.
    
    # Actually wait, vhaddpd for 128-bit:
    #   d[0] = a[0] + b[0]  -- no
    #   From Intel manual: VADDPD / VSDPD / VADDPD
    #   For 128-bit:
    #     DEST[63:0] = SRC1[63:0] + SRC2[63:0]
    #     DEST[127:64] = SRC1[127:64] + SRC2[127:64]
    #   That's just vaddpd! Not what I want.
    
    # VHPADDPD:
    #   DEST[63:0] = SRC1[63:0] + SRC1[127:64]
    #   DEST[127:64] = SRC1[63:0] + SRC1[127:64]  (for 128-bit, both same)
    #   Wait, let me check:
    #   VHPADDPD for 128-bit:
    #     DEST[63:0] = SRC1[63:0] + SRC1[127:64]
    #     DEST[127:64] = SRC1[127:64] + SRC1[63:0]
    #   So yes, VHPADDPD %xmm0, %xmm0, %xmm0 gives [p+q, p+q]
    #   
    # Is VHPADDPD available? It's SSE3. Should be fine.
    
    # But to be safe and stick to SSE2/AVX, let me just do it with general registers.
    
    # Extract both doubles:
    # Lower 64: 
    # Upper 64: use a shuffle
    
    # I'll use this approach:
    #   Save lower 64 of xmm0 to memory? No.
    #   Use: movq to get lower, then for upper, use a permute.
    
    # Let me just use vpermilps properly:
    vmovapd %xmm0, %xmm1          # xmm1 = [p, q]
    # We want to isolate q (upper 64) and put it in lower 64.
    # q consists of 32-bit words at positions 2 and 3.
    # vpermilps $0x00, %xmm1, %xmm1, %xmm1 would give [word0, word0, word0, word0]
    # We want [word2, word3, ?, ?]
    # Mask: lane0=word2(2), lane1=word3(3), lane2=word2(2), lane3=word3(3)
    # = 0b11_10_11_10 = 0xDA
    vpermilps $0xDA, %xmm1, %xmm1, %xmm1   # xmm1 = [q_lo, q_hi, q_lo, q_hi] = [q, q]
    
    # Now xmm0 = [p, q], xmm1 = [q, q]
    # vaddsd %xmm1, %xmm0, %xmm0  gives p + q in low 64 bits.
    vaddsd  %xmm1, %xmm0, %xmm0
    
    # xmm0 now has p+q in low 64 bits.
    # rdx = rax (the multiple of 4 count in bytes? No, rdx was in bytes)
    # Actually rdx was the byte offset, so rdx = rax * 8
    # We need to continue the scalar loop from element rax (which is rdx/8)
    
    # Convert: number of elements done = rax (from the and ~3)
    # Set up scalar loop from element rax to n
    movq    %rax, %rdx            # rdx = number of elements to start at (element index)
    # rdx is element index, need to multiply by 8 for byte offset
    leaq    (%rsi, %rdx, 8), %r8  # r8 = &x[rdx]
    
.Lscalar:
    cmpq    %rcx, %rdx
    jge     .Ldone
    vmovsd  (%r8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rdx
    addq    $8, %r8
    jmp     .Lscalar
    
.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.Lonly_scalar:
    vpxor   %xmm0, %xmm0, %xmm0
    xorl    %edx, %edx
    leaq    (%rsi), %r8
    
.Lscalar2:
    cmpq    %rcx, %rdx
    jge     .Ldone2
    vmovsd  (%r8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rdx
    addq    $8, %r8
    jmp     .Lscalar2
    
.Ldone2:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
