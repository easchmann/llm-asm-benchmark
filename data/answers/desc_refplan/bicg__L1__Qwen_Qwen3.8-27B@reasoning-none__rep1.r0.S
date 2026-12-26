    .section .text
    .globl bicg
    .type bicg, @function

bicg:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = s
    # r8  = q
    # r9  = p
    # 8(%rsp) = r

    movq    8(%rsp), r10          # r10 = r

    # Clear s to zero: s[0..m-1] = 0
    # Vector part: 4 doubles at a time
    movq    rdi, rax              # rax = m (column count)
    movq    rax, r11
    # r11 = m & -4
    movq    rax, r11
    andq    $-4, r11
    leaq    r11, r12
    negq    r12                   # r12 = - (m & -4) = -(r11)
    addq    r11, r12              # r12 = 0 ... hmm, let me redo this
    # Actually let me just use r11 = m & -4 directly
    # r11 is already m & -4 from the andq above
    # But I need to be careful. Let me recompute:
    # rax = m, r11 = m & -4
    # Vector clear loop: while j < r11 (where j starts at 0, step 4)
    # Since r11 <= m and r11 is multiple of 4, we loop (r11/4) times

    movq    $0, rax               # j = 0
    cmpl    $0, %r11d
    jle     .Lclear_s_done
.Lclear_s_loop:
    vpxor   %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (rcx,%rax,8)
    addq    $4, rax
    cmpq    rax, r11
    jl      .Lclear_s_loop
.Lclear_s_done:

    # Scalar tail for clearing s
    movq    r11, rax              # j = m & -4
    cmpq    rax, rdi              # compare with m
    jge     .Lclear_s_all_done
.Lclear_s_tail:
    vmovupd $0.0, (%rcx,%rax,8)   # Actually use vpxor
    # Use a proper zero
    # Let me just do scalar store of 0.0
    # Simpler: use a zeroed xmm
    # Actually let me just store 0.0 directly
    # I'll use a different approach: set to 0 via vpcmpeqd/vmov
    # Simplest: use scalar double 0
    # In AT&T, I can't directly mov a double. Let me use a constant or xmm.
    # Let me just use the fact that I can zero an xmm:
    # But I already used ymm0 above. Let me just do:
    #   vpxor %xmm0,%xmm0,%xmm0
    #   vmovsd %xmm0, (%rcx,%rax,8)
    # But that's extra instructions. Let me use a pre-computed zero in memory?
    # No, let me just do it properly:
    vpxor   %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)
    addq    $1, rax
    cmpq    rax, rdi
    jl      .Lclear_s_tail
.Lclear_s_all_done:

    # Now main loop over rows
    # rdx = A (current row pointer)
    # rcx = s
    # r8  = q
    # r10 = r
    # r9  = p
    # rsi = n (remaining rows)
    # rdi = m
    # r11 = m & -4

    cmpq    $0, rsi
    jle     .Lall_done

.Louter_loop:
    # For row i:
    #   q[i] = sum_j A[i][j] * p[j]
    #   for each j: s[j] += r[i] * A[i][j]

    # Load r[i] into ymm3 (broadcast)
    vmovsd  (r10), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Clear ymm2 for accumulation
    vpxor   %ymm2, %ymm2, %ymm2

    # Vector part: j from 0 to r11-1, step 4
    movq    $0, rax               # j = 0
    cmpq    $0, r11
    jle     .Lvec_done

.Linner_vec:
    # Load A[i][j..j+3] into ymm4
    vmovupd (rdx,%rax,8), %ymm4
    # Load p[j..j+3] into ymm5
    vmovupd (r9,%rax,8), %ymm5
    # ymm2 += ymm4 * ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    # s[j..j+3] += A[i][j..j+3] * r[i]
    # ymm6 = ymm4_original * ymm3  (but we overwrote ymm4 with ymm4*ymm5)
    # Let me reload A into ymm6
    vmovupd (rdx,%rax,8), %ymm6
    vmulpd  %ymm3, %ymm6, %ymm6
    # s[j..j+3] += ymm6
    vmovupd (rcx,%rax,8), %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (rcx,%rax,8)

    addq    $4, rax
    cmpq    rax, r11
    jl      .Linner_vec
.Lvec_done:

    # Scalar tail: j from r11 to m-1
    movq    r11, rax
    cmpq    rax, rdi
    jge     .Lscalar_done

.Linner_scalar:
    # Load A[i][j]
    vmovsd  (rdx,%rax,8), %xmm4
    # Load p[j]
    vmovsd  (r9,%rax,8), %xmm5
    # sum += A * p
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    # s[j] += A[i][j] * r[i]
    # ymm3 has r[i] broadcast, but for scalar use xmm3
    # xmm3 has r[i] in low 64 bits (from vbroadcastsd, low 64 bits = r[i])
    vmulsd  %xmm3, %xmm4, %xmm4   # xmm4 was overwritten! Need to reload A
    # Oops, xmm4 now holds A*p. Need A again.
    # Let me redo: reload A into xmm6
    vmovsd  (rdx,%rax,8), %xmm6
    vmulsd  %xmm3, %xmm6, %xmm6
    vmovsd  (rcx,%rax,8), %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (rcx,%rax,8)

    addq    $1, rax
    cmpq    rax, rdi
    jl      .Linner_scalar
.Lscalar_done:

    # Reduce ymm2 to scalar sum
    # ymm2 has 4 doubles: [s0, s1, s2, s3] (low to high)
    # We need sum of all 4
    # Move high 128 bits to xmm5
    vpermilpd $0x10, %ymm2, %ymm5  # Hmm, let me think
    # Actually: vpshufd or vpermilpd to get high 2 doubles
    # vpermilpd $0x11, %ymm2, %ymm5 would give [s2, s3, s2, s3]
    # Then add low 128 and high 128
    vpermilpd $0x11, %ymm2, %ymm5
    vaddpd  %xmm5, %xmm2, %xmm2    # Now xmm2 has [s0+s2, s1+s3, ..., ...]
    # Now need to add the two doubles in xmm2
    # Use hadd or shufpd
    vshufpd $0x01, %xmm2, %xmm2, %xmm2  # Hmm, vshufpd $1, x, x, x gives [x1, x1, x1, x1]
    # Let me use a different approach:
    # After vaddpd, xmm2 = [s0+s2, s1+s3, s0+s2, s1+s3]
    # I want (s0+s2) + (s1+s3)
    # vshufpd $1, %xmm2, %xmm2, %xmm2: 
    #   vshufpd imm, a, b, c: result[i] = b[(a>>i)&1]<<1 | (a>>i)&1 ... 
    #   For imm=0x01: 
    #     dst[0] = src1[1] (from first operand)
    #     dst[1] = src2[1] (from second operand)  
    #   Wait, let me just use haddps or a simpler method.
    # Simpler: just extract and add scalar
    # Actually, let me just do:
    # movhlps to get high to low, then add
    # Or: vshufpd $0x1, %xmm2, %xmm2, %xmm2
    # vshufpd $0x01: 
    #   bit0: select from src1[1] -> dst[0]
    #   bit1: select from src2[1] -> dst[1]
    #   bit2: select from src1[3] -> dst[2]
    #   bit3: select from src2[3] -> dst[3]
    # With both operands same: dst = [x1, x1, x3, x3]
    # That's not quite right. Let me just do:
    # Extract low and high separately.
    
    # Let me restart the reduction more carefully.
    # ymm2 = [a, b, c, d] (low to high 128-bit lanes: [a,b] in low, [c,d] in high)
    # vpermilpd $0x11, %ymm2, %ymm5 -> [c, d, c, d]
    # vaddpd low128(xmm2) + xmm5 -> [a+c, b+d, a+c, b+d]
    # Now I have [a+c, b+d, a+c, b+d] in xmm2
    # To get total: (a+c) + (b+d)
    # vshufpd $0x01, %xmm2, %xmm2, %xmm2:
    #   For imm byte 0x01: 
    #     bit 0 (0): src1[1] -> dst[0]  => b+d
    #     bit 1 (0): src2[1] -> dst[1]  => b+d  
    #     bit 2 (0): src1[3] -> dst[2]  => b+d
    #     bit 3 (0): src2[3] -> dst[3]  => b+d
    #   Wait that gives all b+d. That's wrong.
    #
    # Let me just use haddps:
    # vhaddpd %xmm2, %xmm2, %xmm2:
    #   dst[0] = src1[0] + src1[1] = (a+c) + (b+d)
    #   dst[1] = src2[0] + src2[1] = (a+c) + (b+d)
    #   dst[2] = src1[2] + src1[3] = (a+c) + (b+d)
    #   dst[3] = src2[2] + src2[3] = (a+c) + (b+d)
    # Perfect!
    vhaddpd %xmm2, %xmm2, %xmm2
    # Now xmm2[0] has the total sum. Store to q[i]
    vmovsd  %xmm2, (r8)

    # Advance pointers
    addq    rdi, r12              # r12 should be 8*m ... wait, I need 8*m
    # Actually I need to advance rdx by 8*m
    # Let me compute 8*m. I have m in rdi.
    # 8*m = m << 3
    # I didn't precompute this. Let me just use lea or mov+shift.
    # For each iteration of outer loop, rdx += 8*m
    # Let me precompute 8*m at the start of the outer loop? Or just compute inline.
    # Actually, I can compute it once before the outer loop and reuse.
    # But I'm already in the loop. Let me just compute:
    # r12 = 8*m. I'll use a temporary.
    # Actually, I realize I should have precomputed this. Let me restructure.
    # For now, compute:
    movq    rdi, r12
    salq    $3, r12               # r12 = 8*m
    addq    r12, rdx              # rdx += 8*m
    addq    $8, r10               # r10 += 8
    addq    $8, r8                # r8 += 8
    decq    rsi
    jnz     .Louter_loop

.Lall_done:
    vzeroupper
    ret
    .size bicg, .-bicg
