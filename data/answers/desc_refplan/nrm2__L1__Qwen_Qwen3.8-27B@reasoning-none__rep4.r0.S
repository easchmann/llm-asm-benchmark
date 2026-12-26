    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # Return in xmm0

    # Check if n < 4, if so, do scalar only
    cmpq $4, %rdi
    jl .Lscalar_only

    # Vector part: process 4 doubles at a time
    # rax = n & ~3 (largest multiple of 4 <= n)
    andq $-4, %rdi, %rax

    xorps %xmm0, %xmm0
    vmovdqa %ymm0, %ymm0   # zero ymm0 (all 4 lanes)

    # Loop: vector iteration
    # %rcx = current index i
    # %rax = limit (multiple of 4)
    # %rsi = base pointer x
    xorl %ecx, %ecx         # i = 0

.Lvec_loop:
    # Load 4 doubles (32 bytes) from x + 8*i
    # 8*i = 8 * ecx
    # Use vmovupd for unaligned load
    vmovupd 8*(%rcx), %ymm1
    # Actually, we need to compute the address: x + 8*ecx
    # rsi is x, so address = rsi + 8*ecx

.Lvec_loop2:
    vmovupd 8*(%rcx,%rsi), %ymm1
    vmulps %ymm1, %ymm1, %ymm1
    vaddps %ymm1, %ymm0, %ymm0

    addl $4, %ecx
    cmpl %eax, %ecx
    jl .Lvec_loop2

    # Reduce the 4 lanes of ymm0 into the low lane of xmm0
    # Move upper 128 bits of ymm0 to xmm1
    vextractf128 $1, %ymm0, %xmm1
    # Add upper half to lower half
    vaddps %xmm1, %xmm0, %xmm0
    # Now xmm0 has [a+c, b+d, ?, ?]
    # Shufpd to get [b, a+c, ?, ?] from xmm0? No, let's use shufpd.
    # We want to add element 0 and element 1.
    # shufpd with mask 0x01: select [1, 0, ?, ?]
    movhlps %xmm0, %xmm1   # xmm1 = [elem1, elem0, ?, ?]? No.
    # movhlps: move upper to lower. If xmm0 = [a, b, c, d], then movhlps gives [b, a, ?, ?] in xmm1? No.
    # movhlps xmm1, xmm0: xmm1 gets the upper 64 bits of xmm0 in the lower 64 bits.
    # If xmm0 = [v0, v1, v2, v3] (v0 is lowest), then upper 64 bits are [v1, v0]? No.
    # 128-bit XMM: 4 32-bit floats or 2 64-bit doubles.
    # For doubles: [d0, d1, d2, d3] where d0 is at offset 0.
    # Upper 64 bits are d2, d3. movhlps moves (d3, d2) to lower? 
    # Actually, movhlps xmm1, xmm0: xmm1[0:63] = xmm0[64:127].
    # So if xmm0 = [s0, s1, s2, s3] (s0 at byte 0), then xmm1 = [s1, s0, ..., ...] in the lower 64 bits? No, just [s1] in lower 64 bits (for doubles, s1 is the second double).
    # Wait, we're dealing with doubles but using ps (single) instructions. Let's stick with doubles.
    # Actually, since we're using vaddps/vmulps, we're treating them as floats. But doubles are 64-bit.
    # vaddps adds 32-bit floats. That's wrong for doubles!

    # I need to use vaddpd, vmulpd for double precision.
    # Let me restart the reduction properly for doubles.
    # After the vector loop, ymm0 contains 4 double-precision values.
    # ymm0 = [y0, y1, y2, y3] (y0 at offset 0, 64-bit each)
    # vextractf128 $1, %ymm0, %xmm1: xmm1 = [y2, y3]
    # vaddpd %xmm1, %xmm0, %xmm0: xmm0 = [y0+y2, y1+y3]
    # Now we need to add these two doubles.
    # Use movhlpd to move the high double to a temp, then add.
    # movhlpd xmm1, xmm0: xmm1 = [y1+y3, y1+y3]? No.
    # movhlpd xmm1, xmm0: xmm1[0:63] = xmm0[64:127]. So xmm1 = [y1+y3] in lower 64 bits.
    # Then addpd xmm1, xmm0: xmm0[0:63] += xmm1[0:63] => (y0+y2) + (y1+y3)

    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    movhlpd %xmm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0

    # Now xmm0 has the sum of the first (n & ~3) elements.
    # Continue with scalar loop for remaining elements.
    # Current index is in ecx (which is now a multiple of 4, equal to rax)

.Lscalar_loop:
    cmpq %rdi, %rcx
    jge .Lsqrt

    vmovsd 8*(%rcx,%rsi), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $1, %rcx
    jmp .Lscalar_loop

.Lscalar_only:
    xorps %xmm0, %xmm0
    xorq %rcx, %rcx

.Lscalar_only_loop:
    cmpq %rdi, %rcx
    jge .Lsqrt

    vmovsd 8*(%rcx,%rsi), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $1, %rcx
    jmp .Lscalar_only_loop

.Lsqrt:
    # Take square root of xmm0
    # Use vsqrtsd for scalar double square root
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
