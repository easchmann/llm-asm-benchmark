    .globl trmv
    .type trmv, @function

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    # We will use:
    # rsi: pointer to current row of L (advances by 8*n per row)
    # rdx: pointer to x (base, we index into it)
    # rcx: pointer to y (base, we index into it)
    # rdi: n
    # r8: row index i
    # r9: column index j
    # r10: i+1 (number of valid entries in row i)
    # r11: r10 & ~3 (largest multiple of 4 <= i+1)
    # r12: 8*n bytes (row stride in L)
    # ymm0: accumulator for dot product
    # ymm1: temporary

    testq %rdi, %rdi
    je .Lend

    # Compute row stride: 8 * n
    # r12 = n * 8
    movq %rdi, %r12
    salq $3, %r12           # r12 = 8*n

    # Initialize
    xorq %r8, %r8          # i = 0

.Lrow_loop:
    # r8 = i
    # rsi points to L[i][0]
    # rdx points to x[0]
    # rcx points to y[0]

    # Clear accumulator
    vxorpd %ymm0, %ymm0, %ymm0

    # Determine r10 = largest multiple of 4 <= i+1
    leaq 1(%r8), %r10      # r10 = i + 1
    andq $-4, %r10         # r10 = r10 & ~3

    # Vector part: process 4 doubles at a time from column 0 to r10-1
    # rsi points to L[i][0]
    # x base is in rdx
    # r9 = current column offset, starts at 0

    movq %r10, %r11        # r11 = limit (multiple of 4)
    xorq %r9, %r9

.Lvec_loop:
    cmpq %r9, %r11
    jge .Lvec_done
    # Load L[i][j..j+3] from rsi + 8*r9
    # Load x[j..j+3] from rdx + 8*r9
    vmovupd 0(%rsi, %r9, 8), %ymm1
    vmulpd 0(%rdx, %r9, 8), %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %r9
    jmp .Lvec_loop
.Lvec_done:

    # Scalar part: process remaining elements from column r9 to i (inclusive)
    # r9 is now at r10, which is the next unprocessed column
    # We need to go from r9 to r8 (i), inclusive
.Lscalar_loop:
    cmpq %r9, %r8
    jg .Lscalar_done
    # Load L[i][r9] from rsi + 8*r9
    # Load x[r9] from rdx + 8*r9
    vmovsd 0(%rsi, %r9, 8), %xmm1
    vmulsd 0(%rdx, %r9, 8), %xmm1, %xmm1
    # Add to ymm0 (lane 0)
    vaddsd %xmm1, %xmm0, %xmm0
    addq $1, %r9
    jmp .Lscalar_loop
.Lscalar_done:

    # Reduce ymm0 to a scalar sum
    # ymm0 has 4 lanes: sum = lane0 + lane1 + lane2 + lane3
    # We'll extract and add them
    # First, get lane1 into a temp
    vextractf128 $1, %ymm0, %ymm1   # ymm1 lower half = upper 2 doubles of ymm0
    vpunpcklqdq %ymm0, %ymm1, %ymm1  # ymm1 = [lane1, lane0, lane1, lane0] (approx)
    # Actually, let's do it more carefully
    # ymm0 = [a, b, c, d]
    # We want a + b + c + d
    
    # Simple reduction:
    # vextractf128 $1, %ymm0, %ymm1  -> ymm1 = [c, d, c, d] (upper 64-bit lanes)
    # vpunpcklqdq %ymm0, %ymm1, %ymm1 -> ymm1 = [b, c, d, d] ... no this is getting complex
    
    # Let me use a simpler approach: extract each lane and add
    # Actually, the cleanest way for 4 doubles:
    # ymm0 = [a, b, c, d]
    # vextractf128 $0, %ymm0, %xmm1 -> xmm1 = [a, b]
    # vextractf128 $1, %ymm0, %xmm2 -> xmm2 = [c, d]  (but we only have ymm0/ymm1)
    
    # Let me use a different approach. Since we only care about lane 0 after reduction,
    # let's just do:
    # Add upper 128 bits to lower 128 bits
    vextractf128 $1, %ymm0, %ymm1   # ymm1 = [c, d, ?, ?]
    vaddpd %ymm0, %ymm1, %ymm1     # ymm1 = [a+c, b+d, ?, ?]
    # Now sum the two doubles in xmm1
    # Get the high double of xmm1 and add to low
    # vpshufd or vpermilpd to swap
    
    # Use vpermilpd to swap lanes in xmm1
    vpermilpd $0x5, %ymm1, %ymm1   # swaps lane0 and lane1 in each 128-bit half
    # ymm1 lane0 = b+d, ymm1 lane1 = a+c
    vaddsd %xmm1, %xmm1, %xmm1     # Wait, that's not right either
    
    # Let me think again. After vaddpd:
    # ymm1 = [a+c, b+d, c, d] (only lower 128 bits matter)
    # We want (a+c) + (b+d)
    # Extract high 64-bit of lower 128: that's b+d
    # Use vextractf128 or just use vpermilpd to bring b+d to low lane
    vextractf128 $0, %ymm1, %xmm1  # xmm1 = [a+c, b+d]
    # Now swap and add
    vshufps $0x1, %xmm1, %xmm1, %xmm1  # This doesn't work for doubles well
    # Actually, for doubles: 
    # vpermilpd $0x1, %xmm1, %xmm1 -> [b+d, a+c, ...]
    # Then vaddsd
    vpermilpd $0x1, %xmm1, %xmm1    # xmm1 = [b+d, a+c, ...]
    vaddsd %xmm1, %xmm0, %xmm0      # This is wrong, we need to add to accumulator
    
    # Let me restart the reduction more carefully
    # Actually, I made a mess. Let me use a cleaner approach.
    
    # The issue: I need to properly reduce ymm0 to a single scalar.
    # Let me just do it step by step with the original ymm0.
    
    # Restart: after the loops, ymm0 contains the vector sum in all 4 lanes.
    # But wait - in the scalar loop, I'm only adding to lane 0 of ymm0.
    # So ymm0 = [a+b+c+d + scalar_sum, b, c, d]
    # No wait, that's not right either. Let me re-examine.
    
    # In the vector loop, we accumulate into ymm0 using vaddpd, so all 4 lanes get sums.
    # In the scalar loop, we only add to lane 0 (xmm0).
    # So after both loops: ymm0 = [vec_lane0 + scalar, vec_lane1, vec_lane2, vec_lane3]
    
    # We need to sum all 4 lanes: (vec_lane0 + scalar) + vec_lane1 + vec_lane2 + vec_lane3
    
    # This is getting complicated. Let me simplify by doing the full reduction.
    
    # Actually, I realize there's a subtle bug: in the scalar loop, I'm adding to %xmm0 
    # which is lane 0 of ymm0. But the vector part has non-zero values in lanes 1, 2, 3.
    # So I need to sum all 4 lanes.
    
    # Let me do a proper 4-lane reduction:
    # ymm0 = [p, q, r, s] where p includes the scalar contribution
    # We want p + q + r + s
    
    vextractf128 $1, %ymm0, %ymm1    # ymm1 = [r, s, r, s]
    vaddpd %ymm0, %ymm1, %ymm1       # ymm1 = [p+r, q+s, r, s]
    vextractf128 $0, %ymm1, %xmm1    # xmm1 = [p+r, q+s]
    vpermilpd $0x1, %xmm1, %xmm1     # xmm1 = [q+s, p+r]
    vaddsd %xmm1, %xmm1, %xmm1       # Hmm, no. vaddsd adds low to low.
    # Actually: vaddsd %xmm1, %xmm1, %xmm1 would give [q+s + (q+s)?] No...
    # vaddsd dst, src, dst: dst[63:0] += src[63:0]
    # So if xmm1 = [q+s, p+r], then vaddsd %xmm1, %xmm1, %xmm1 gives [2*(q+s), ...]
    # That's wrong. I need to add the two doubles together.
    
    # Let me use: 
    # xmm1 = [p+r, q+s]
    # I want (p+r) + (q+s)
    # vshufpd $0x1, %xmm1, %xmm1, %xmm1 -> [q+s, q+s, p+r, p+r] (shuffle)
    # No, let me just:
    # Move high double to low
    # vpermilpd $0x1 gives [q+s, p+r, ...]
    # Then I need to add low of original to low of swapped
    # This is getting too convoluted.
    
    # Simplest: just use scalar adds
    # Extract each double and add
    vmovsd %xmm0, 0(%rsp)           # Save p to stack? No, we don't want to use stack unnecessarily
    
    # OK, let me just redo this part cleanly. I'll restructure.

.Lend:
    vzeroupper
    ret

    .size trmv, .-trmv
