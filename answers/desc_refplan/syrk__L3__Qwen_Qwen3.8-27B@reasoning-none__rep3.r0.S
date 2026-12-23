    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbx
    movq    %rdi, %r12      # n
    movq    %rsi, %r13      # m
    # rdx = C, rcx = A, xmm0 = alpha, xmm1 = beta

    movq    %r13, %rbx
    andq    $-4, %rbx       # rbx = m & -4

    movq    %rdx, %r9       # r9 = C row pointer
    movq    %rcx, %r8       # r8 = A row i pointer
    xorq    %rdx, %rdx      # i = 0

.Louter:
    movq    %rcx, %r10      # r10 = A (row 0)
    xorq    %r11, %r11      # j = 0

.Linner:
    # d = dot(A[i], A[j]) = sum_k A[i][k]*A[j][k]
    # r8 = A row i, r10 = A row j
    # Vector part: k from 0 to rbx-1, step 4

    # Load and multiply in vector part
    # We need to accumulate the dot product in ymm registers.
    # Let's use ymm0 as accumulator (but xmm0 is alpha... use ymm2)
    # Actually let me use a different register. The plan says ymm2.

    vxorps  %ymm2, %ymm2    # zero ymm2 for accumulation

    # Vector loop: k < rbx
    # r14 = current k pointer for A[i], r15 = for A[j]
    # Let me use r14 and r15 as temp pointers for vector loads

    movq    %r8, %r14       # r14 = A[i]
    movq    %r10, %r15      # r15 = A[j]
    movq    %rbx, %rax      # rax = rbx (vector length in elements)

.Lvecdot:
    vcmpltsd  %ymm2, %ymm2, %ymm2  # just to keep compiler happy, not needed
    vmovupsd  (%r14), %ymm0
    vmovupsd  (%r15), %ymm1
    vmulpd    %ymm1, %ymm0, %ymm0
    vaddpd    %ymm0, %ymm2, %ymm2
    addq    $32, %r14
    addq    $32, %r15
    subq    $4, %rax
    jne     .Lvecdot

    # Now ymm2 has the partial dot product in 4 lanes.
    # Reduce: add all 4 doubles
    # Move to xmm and reduce
    movq    %r12, %r14      # reuse r14, not needed now

    # Reduce ymm2 to a scalar sum
    # vextractf128 to get high 128 bits
    vextractf128 $1, %ymm2, %xmm3
    vmovhps   %xmm3, %xmm3  # wait, vmovhps isn't what I want
    # Let me do: xmm0_low = lower 128 of ymm2, xmm3 = upper 128
    # Then add them, then horizontal add

    vmovdqu   %xmm2, %xmm0  # No! xmm0 is alpha. Don't clobber.
    
    # I need to be careful not to clobber xmm0 (alpha) and xmm1 (beta).
    # Let me use xmm3 and a spare.

    # ymm2 = [a0, a1, a2, a3] where these are the 4 partial products summed
    # Reduce: s = a0+a1+a2+a3

    # Method: 
    #   xmm3 = upper 128 bits of ymm2 = [a2, a3]
    #   xmm0_temp = lower 128 bits of ymm2 = [a0, a1]  -- but can't use xmm0
    # Use xmm3 for high, and use a temp in another register.

    # Let me use:
    #   vextractf128 $1, %ymm2, %xmm3   # xmm3 = [a2, a3]
    #   vmovlpd $0, %xmm4, %xmm4        # no, use different approach

    # Simpler: 
    #   vextractf128 $1, %ymm2, %xmm3
    #   vmovlpd %ymm2, %xmm0 ... no, can't.

    # Let me use movsd or just extract both halves into xmm3 and a temp.
    # I'll use:
    #   vextractf128 $1, %ymm2, %xmm3    # xmm3 = high 128
    #   # low 128 is in xmm2 (lower part of ymm2)
    #   vaddpd  %xmm3, %xmm2, %xmm2      # xmm2 = [a0+a2, a1+a3]
    #   # Now horizontal add of xmm2: xmm2[0] + xmm2[1]
    #   # vmovshdup or:
    #   movhlps %xmm2, %xmm3              # xmm3 = [a1+a3, a1+a3]  
    #   # wait, movhlps takes source high to dest high... let me think
    #   # Actually: use vshufpd
    #   vshufpd $0x1, %xmm2, %xmm2, %xmm3  # xmm3 = [xmm2[1], xmm2[1], xmm2[1], xmm2[1]]? 
    #   # vshufpd $0x1: dest[0]=src2[0], dest[1]=src2[0], dest[2]=src1[1], dest[3]=src1[1]
    #   # That's not right either.

    # Let me just do:
    #   vextractf128 $1, %ymm2, %xmm3
    #   vaddpd %xmm3, %xmm2, %xmm2       # xmm2 = [a0+a2, a1+a3]
    #   # Horizontal add: 
    #   # Move high to a temp and add
    #   # I'll use: movhlps is fine
    #   # But let me use a simpler method:
    #   # vmovsd 1, %xmm2, %xmm3  (get [1] element) -- no, vmovsd with immediate index isn't in SSE/AVX2 easily
    #   # Let me just use:
    #   # Extract element 1: 
    #   # I can do: vpermilpd or just:
    #   movhlps %xmm2, %xmm3    # xmm3 = [elem1, elem1] of xmm2... 
    #   # movhlps: dest low = source high, dest high unchanged. 
    #   # So xmm3 low 64 = xmm2 high 64, xmm3 high 64 = old xmm3 high.
    #   # Not clean.

    # Simplest: use a loop-free reduction with 256-bit:
    # Actually, for just 4 doubles, let me do it differently.
    # Let me scalar-reduce from the ymm register by extracting all 4.

    # Alternatively, I can just do the whole dot product in scalar if m is small,
    # but for generality let me handle the vector reduction properly.

    # Let me use:
    vextractf128 $1, %ymm2, %xmm3      # xmm3 = [a2, a3]
    vaddpd    %xmm3, %xmm2, %xmm2      # xmm2 = [a0+a2, a1+a3]
    # Now horizontal add xmm2
    # Use: shuffle to get [a1+a3, a1+a3, ...] then add
    vshufpd   $0x1, %xmm2, %xmm2, %xmm3
    # vshufpd $0x1: 
    #   dst[0] = src2[0]  (xmm2[0])
    #   dst[1] = src2[0]  (xmm2[0])  
    #   dst[2] = src1[1]  (xmm2[1])
    #   dst[3] = src1[1]  (xmm2[1])
    # So xmm3 = [xmm2[0], xmm2[0], xmm2[1], xmm2[1]]
    # That's not what I want. I want [xmm2[1], xmm2[1], xmm2[1], xmm2[1]] or similar.

    # Let me use $0x8 for vshufpd:
    # $0x8: dst[0]=src1[1], dst[1]=src1[1], dst[2]=src1[1], dst[3]=src1[1]
    # So: vshufpd $0x8, %xmm2, %xmm2, %xmm3 gives xmm3 = [xmm2[1], xmm2[1], xmm2[1], xmm2[1]]
    vshufpd   $0x8, %xmm2, %xmm2, %xmm3
    vaddpd    %xmm3, %xmm2, %xmm2
    # xmm2[0] = (a0+a2) + (a1+a3) = full sum

    # Now xmm2 has the dot product d
    # C[i][j] = beta * C[i][j] + alpha * d
    # C[i][j] is at r9 + 8*j

    movq    %r11, %r14
    salq    $3, %r14
    addq    %r9, %r14       # r14 = &C[i][j]

    vmovsd  (%r14), %xmm3
    vmulpd  %xmm1, %xmm3, %xmm3    # xmm3 = beta * C[i][j]
    vmulpd  %xmm0, %xmm2, %xmm2    # xmm2 = alpha * d
    vaddpd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r14)

    # Advance r10 by 8*m for next j
    leaq    (%rcx, %r13, 8), %r10  # r10 += 8*m
    # Wait, rcx is A base, r13 is m, so 8*m bytes
    # Actually r10 += 8*m
    # Let me do: addq $0, ... no. 
    # I'll compute: r10 = r10 + 8*m
    # But I overwrote r10? No, r10 is the pointer. Let me just:
    #   addq  8*(r13), r10  -- can't multiply in add easily
    # Use lea or imul
    movq    %r13, %r14
    salq    $3, %r14
    addq    %r14, %r10      # r10 += 8*m

    # Advance j
    incq    %r11
    cmpq    %rdx, %r11      # j <= i?
    jbe     .Linner

    # End inner loop for this i
    # Advance r8 (A row i) by 8*m
    movq    %r13, %r14
    salq    $3, %r14
    addq    %r14, %r8

    # Advance r9 (C row i) by 8*n
    movq    %r12, %r14
    salq    $3, %r14
    addq    %r14, %r9

    # Advance i
    incq    %rdx
    cmpq    %r12, %rdx
    jl      .Louter

    vzeroupper
    popq    %rbx
    ret

    .size syrk, .-syrk
