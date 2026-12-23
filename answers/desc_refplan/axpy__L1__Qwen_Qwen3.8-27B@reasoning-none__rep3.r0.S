    .globl axpy
    .text
    .p2align 4
    .type axpy, @function

axpy:
    # rdi = n, rsi = x, rdx = y, xmm0 = a
    # System V: xmm0 carries the double 'a'

    # Save nothing; we only use caller-saved registers (rdi, rsi, rdx, rcx, rax, ymm0-ymm1)
    # But wait - rdi, rsi, rdx are caller-saved, so we can destroy them.
    # Let's set up our registers.

    # rax = n & -4 (round down to multiple of 4)
    mov     rax, rdi          # rax = n
    and     rax, rax, -4      # rax = n & -4 (round down to multiple of 4)
    # Note: -4 in assembly is 0xFFFFFFFFFFFFFFFC, and 'and rax, -4' works since
    # the second operand is a constant. But AT&T syntax: and $-4, rax
    
    # Actually, let me be more careful with AT&T syntax.
    # and $-4, rax  rounds down to multiple of 4.

    # Broadcast a to ymm0
    # xmm0 holds 'a' as a double. We need to broadcast it to all 4 lanes of ymm0.
    movsd   xmm0, xmm0        # ensure xmm0 is properly in place (it already is)
    # Broadcast: vinsertf128 to get 256-bit with low 128 = a, then vbroadcastsd
    # Actually, simpler: use vpbroadcastq to broadcast the low 64 bits to all 4 lanes?
    # No, vpbroadcastq broadcasts a 64-bit value from memory. For register, we can:
    # 1. vpshufd or vpermq after getting a in 256-bit form.
    
    # Better approach: 
    #   vinsertf128 ymm0, ymm0, xmm0, 1  -- no, that's wrong.
    # Let's do:
    #   vmovsd ymm0, xmm0   -- this zero-extends? No, in VEX encoding, vmovsd from XMM to YMM
    #   Actually, for broadcasting a scalar double to 4 lanes:
    #   We can use: vpbroadcastq ymm0, [memory] but we want from register.
    
    # Cleanest: broadcast using shift/permute
    # ymm0 low 64 bits = a. We want all 4 x 64-bit lanes = a.
    # vinsertf128 ymm0, ymm0, xmm0, 1 would put xmm0 in high 128 bits, but that's only 2 lanes.
    # Hmm, let me think again.
    
    # Approach: 
    #   movsd xmm1, xmm0       # xmm1 = a (just copy, or use same)
    #   vpunpcklqdq ymm0, xmm0, xmm0  # ymm0 = [a, 0, 0, 0]? No...
    #   Actually vpunpcklqdq ymm0, xmm0, xmm0 gives ymm0 = {xmm0[127:64], xmm0[63:0], xmm0[127:64], xmm0[63:0]}
    #   which is [a, a, 0, 0] if xmm0 only has a in low 64 bits... no wait.
    #   vpunpcklqdq ymm0, xmm0, xmm0: interleave low 64-bit of each operand.
    #   Result: ymm0[63:0] = xmm0[63:0], ymm0[127:64] = xmm0[63:0], ymm0[191:128] = xmm0[127:64], ymm0[255:192] = xmm0[127:64]
    #   So if xmm0 = [a, 0] (low=a, high=0), then ymm0 = [a, a, 0, 0]. Not quite.
    
    # Best approach: use vpbroadcastq from a temporary, or:
    #   vbroadcastsd ymm0, qword ptr [memory] -- but we don't have memory.
    
    # Let me just use two steps with vinsertf128:
    #   vextractf128 xmm1, xmm0, 0  -- no...
    
    # Actually the simplest clean way:
    #   vmovq  ymm0, xmm0   # ymm0 = [a, 0, 0, 0] (movq zero-extends)
    #   vmovq  ymm1, xmm0   # ymm1 = [a, 0, 0, 0]
    #   vpermq ymm0, ymm1, 0b01000100  # permute: lane 0 from ymm1 lane 0, lane 1 from ymm1 lane 0, lane 2 from ymm0 lane 0, lane 3 from ymm0 lane 0
    #   Hmm, vpermq takes imm8 where each 2 bits select a source 64-bit element.
    #   vpermq ymm0, ymm0, 0b01010101 -> lane i from lane (imm8[i*2:i*2+1]) = lane 1? That's wrong.
    #   vpermq ymm0, ymm0, 0b00000000 -> all lanes from lane 0. That works if ymm0 has a in lane 0.
    
    # So:
    #   vmovq  ymm0, xmm0   # ymm0 = [a, 0, 0, 0]
    #   vpermq ymm0, ymm0, 0b00000000  # all 4 lanes from lane 0 = a
    
    # That's clean! Let me use that.

    # But actually, there's an even simpler way:
    #   vpbroadcastq doesn't work from register. 
    #   Let me just do:
    
    # Set up broadcast of a into ymm0
    vmovq   ymm0, xmm0          # ymm0 = [a, 0, 0, 0] (64-bit move, zero-extended)
    vpermq  ymm0, ymm0, $0x00  # all 4 lanes = a

    # Now enter the main loop structure.
    # We'll do a combined loop: process 4 elements at a time for the vector part,
    # then handle remaining elements in the scalar part.
    
    # Actually, let me restructure. Let's have:
    #   rcx = 0
    #   Vector loop: while rcx < rax, process 4 doubles
    #   Scalar loop: while rcx < rdi (original n), process 1 double
    
    # But we need to preserve n. Let's save n.
    # Actually rdi still has n. Let's use:
    #   rax = n & -4
    #   rcx = 0
    #   Vector loop: process 4 at a time while rcx < rax
    #   Scalar loop: process 1 at a time while rcx < rdi

    xor     rcx, rcx            # rcx = 0 (index)

    # Vector loop: process 4 doubles at a time
    # While rcx < rax
1:  cmp     rcx, rax
    jge     2f                  # if rcx >= rax, jump to scalar loop

    # Compute offset: rcx * 8
    lea     r8, [rsi + rcx*8]  # pointer to x[rcx]
    lea     r9, [rdx + rcx*8]  # pointer to y[rcx]

    # Load x[rcx..rcx+3]
    vmovupd ymm1, [r8]
    # Multiply by a
    vmulpd  ymm1, ymm1, ymm0
    # Load y[rcx..rcx+3]
    vmovupd ymm2, [r9]
    # Add
    vaddpd  ymm1, ymm1, ymm2
    # Store back to y
    vmovupd [r9], ymm1

    # Advance by 4
    add     rcx, rcx, 4
    jmp     1b

2:  # Scalar part: process remaining elements
    # While rcx < rdi (n)
3:  cmp     rcx, rdi
    jge     4f                  # if rcx >= n, done

    # offset = rcx * 8
    lea     r8, [rsi + rcx*8]
    lea     r9, [rdx + rcx*8]

    # Load x[rcx]
    vmovsd  xmm1, [r8]
    # Multiply by a (xmm0 has a in low 64 bits)
    vmulsd  xmm1, xmm1, xmm0
    # Load y[rcx]
    vmovsd  xmm2, [r9]
    # Add
    vaddsd  xmm1, xmm1, xmm2
    # Store back
    vmovsd  [r9], xmm1

    # Advance by 1
    add     rcx, rcx, 1
    jmp     3b

4:  # Clean up AVX state
    vzeroupper
    ret

    .size axpy, .-axpy
