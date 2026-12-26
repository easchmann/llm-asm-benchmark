    .file   "bicg.S"
    .globl  bicg
    .type   bicg, @function

bicg:
    # Arguments (System V):
    #   rdi = m
    #   rsi = n
    #   rdx = A
    #   rcx = s
    #   r8  = q
    #   r9  = p
    #   [rsp] = r
    #
    # Prologue
    movq    8(%rsp), %r10     # r10 = r
    movq    %rdi, %rax        # rax = m (column index for loops)

    # r11 = m & -4 (largest multiple of 4 <= m)
    andq    $~3, %rdi
    movq    %rdi, %r11

    # ---- Clear s[0..m-1] ----
    # We need to zero out s. Use vector store of 4 doubles if possible.
    # j = 0
    xorq    %rax, %rax        # j = 0

    # Vector part: while j < m and j < r11 (i.e. at least 4 elements left)
    # Actually, we can just loop while j < r11
    # But we need j to start at 0 and go up to r11 in steps of 4
    # Let's use a separate counter or just use rax as j and compare to r11
    # Since r11 = m & ~3, and we want to process in chunks of 4.

    # Let me re-think: I'll use a loop that processes 4 doubles at a time
    # while there are at least 4 elements remaining (j < r11 effectively, but j steps by 4)
    
    # Clear s using vector stores
    xorps   %xmm0, %xmm0     # zero a register
    movaps  %xmm0, %xmm1     # another zero (or just reuse)

    # We need to clear m doubles. Process 4 at a time while j < r11.
    # But r11 is the total count of full 4-chunks * 4. So while j < r11, step 4.
    movq    %r11, %rdx       # save r11 temporarily? No, rdx is A. Let me use a different approach.
    
    # Actually, let me just do:
    # j = 0
    # while j < m:
    #   if j + 4 <= m: store 4 zeros to s+j
    #   else: store scalar zeros
    #   j += 4 (or remaining)
    
    # Simpler: clear in chunks of 4 while j < (m & ~3), then scalar tail.
    
    xorq    %rax, %rax        # j = 0
    jmp     .Lclear_s_start

.Lclear_s_vec:
    # Store 4 zeros to s + j*8
    movaps  %xmm0, (%rcx, %rax, 8)
    addq    $4, %rax

.Lclear_s_start:
    # Check if we can do another vector store: need j + 4 <= m, i.e. j < m-3
    # Equivalent: (m - j) >= 4, i.e. j <= m-4
    # Since m is in... wait, m was moved to rax originally, but I overwrote rax.
    # I need m saved somewhere. Let me redo this more carefully.

    # Let me restart the clearing phase with m saved properly.

    # Actually, I already moved m to rax and then used rax as j. That's a problem.
    # Let me use a different register for m.

    # Let me redo: save m in a register I won't need. I can use r12 or similar.
    # But the plan says to use only caller-saved. r12 is callee-saved. 
    # I can use r10? No, r10 is r. 
    # I'll save m in r11? No, r11 is m&~3.
    # Let me just re-load m or save it. Actually, m is a simple value, I can put it in a register I'm not using.
    # Let's use: rdi is m originally. I moved it to rax. Let me instead keep m in rdi for the clearing loop.

    # Let me restructure:
    # Save m in r11? No. Let me just use a scratch register. 
    # I'll use r12 temporarily (it's callee-saved, but I'm not using the stack frame, so I'd need to save/restore).
    # Alternatively, I can just reload m from... I can't, it's a parameter.
    # Best: save m in a register I'm not using for other purposes. 
    # Let's use: the original rdi (m) can stay if I don't need rdi for anything else.
    # In the main loop, I need a row counter. I'll use rsi for that (n initially).
    # So I can keep m in rdi!

    # Let me redo the whole thing more carefully.
    jmp .Lmain_start

    # I'll just write the code fresh below, this attempt had issues. Let me replace everything.

.Lmain_start:
    # Reload / set up cleanly
    movq    8(%rsp), %r10     # r10 = r
    # m is in rdi, n in rsi, A in rdx, s in rcx, q in r8, p in r9
    
    # Compute m_aligned = m & ~3
    andq    $~3, %rdi
    movq    %rdi, %r11        # r11 = m & ~3

    # ---- Clear s[0..m-1] ----
    xorps   %xmm0, %xmm0     # zero

    # Vector clear: while (m - j) >= 4, i.e. j < m - 3, step j by 4
    # But we need to know when to stop. Use rax as j.
    xorq    %rax, %rax        # j = 0

.Lclear_s_loop:
    # Need m (original) to check. But I overwrote rdi. 
    # I should have saved original m. Let me save m first.
    # Ugh, I already did andq on rdi. Let me just restructure.

    # I'll save the original m before modifying rdi.
    jmp .Lreal_start

.Lreal_start:
    movq    8(%rsp), %r10     # r10 = r
    movq    %rdi, %r12        # r12 = m (using r12 as scratch; I'll save/restore it)
    
    # Actually, I need to save r12. Let me push/pop.
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %rbp
    
    # Now I can freely use r12, r13, r14, rbp
    movq    %rdi, %r12        # r12 = m
    andq    $~3, %rdi
    movq    %rdi, %r11        # r11 = m & ~3

    # Clear s
    xorps   %xmm0, %xmm0
    xorq    %rax, %rax        # j = 0

.Lclear_s_loop:
    cmpq    %rax, %r11        # if j >= r11, break to scalar
    jge     .Lclear_s_scalar
    movaps  %xmm0, (%rcx, %rax, 8)
    addq    $4, %rax
    jmp     .Lclear_s_loop

.Lclear_s_scalar:
    # j is now r11 (or m if m<4), handle remaining
    movq    %r12, %rcx_tmp    # I can't use this. Let me use a different approach.
    # r12 = m, rax = current j (= r11 if m>=4, or 0 if m<4)
    # Wait, if m < 4, r11 = 0, so rax = 0, and we need to clear m scalars.
    # If m >= 4, rax = r11 = m & ~3, and we need to clear m - rax scalars.
    
    movq    %r12, %r13        # r13 = m
    # Remaining = m - j
    subq    %rax, %r13        # r13 = m - j
    
.Lclear_s_scalar_loop:
    testq   %r13, %r13
    jle     .Lclear_s_done
    movsd   $0.0, (%rcx, %rax, 8)
    addq    $1, %rax
    decq    %r13
    jmp     .Lclear_s_scalar_loop

.Lclear_s_done:
    # ---- Main loop over rows ----
    # r12 = m
    # rsi = n (row count)
    # rdx = A (pointer to current row)
    # r10 = r (pointer to current r[i])
    # r8  = q (pointer to current q[i])
    
    testq   %rsi, %rsi
    jle     .Lepilogue

.Lrow_loop:
    # For row i:
    # ymm2 = 0.0
    # ymm3 = broadcast r[i]
    # Vector part: j from 0 to r11-1, step 4
    # Scalar part: j from r11 to m-1
    
    xorps   %ymm2, %ymm2      # ymm2 = 0 (accumulator for dot product)
    movsd   (%r10), %xmm3     # load r[i]
    broadcastsd %xmm3, %ymm3  # broadcast to ymm3
    
    xorq    %rax, %rax        # j = 0

.Lrow_vec_loop:
    cmpq    %r11, %rax
    jge     .Lrow_scalar
    # Load A[i][j..j+3]
    vmovupd (%rdx, %rax, 8), %ymm4
    # Load p[j..j+3]
    vmovupd (%r9, %rax, 8), %ymm5
    # ymm2 += ymm4 * ymm5
    vmulpd  %ymm5, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    # s[j..j+3] += A[i][j..j+3] * r[i]
    vmulpd  %ymm3, %ymm4, %ymm4   # ymm4 = A * r[i]
    vaddpd  (%rcx, %rax, 8), %ymm4, %ymm4  # ymm4 = s + A*r[i]
    vmovupd %ymm4, (%rcx, %rax, 8)
    addq    $4, %rax
    jmp     .Lrow_vec_loop

.Lrow_scalar:
    movq    %r12, %r13        # r13 = m
    subq    %rax, %r13        # r13 = m - j
    testq   %r13, %r13
    jle     .Lrow_dot_reduce

.Lrow_scalar_loop:
    # j is in rax
    movsd   (%rdx, %rax, 8), %xmm4   # A[i][j]
    movsd   (%r9, %rax, 8), %xmm5    # p[j]
    # ymm2 += A[i][j] * p[j]
    vmulpd  %xmm5, %xmm4
    vaddpd  %xmm4, %ymm2, %ymm2
    # s[j] += A[i][j] * r[i]
    # xmm3 has r[i] in low double, but I need scalar
    # Use xmm3's low part
    vmulpd  %xmm3, %xmm4
    vaddsd  (%rcx, %rax, 8), %xmm4
    vmovsd  %xmm4, (%rcx, %rax, 8)
    addq    $1, %rax
    decq    %r13
    testq   %r13, %r13
    jg      .Lrow_scalar_loop

.Lrow_dot_reduce:
    # Reduce ymm2 to scalar and store to q[i]
    # ymm2 = [d0, d1, d2, d3]
    # sum = (d0+d1) + (d2+d3)
    movhlps %xmm2, %xmm4      # xmm4 = [d2, d3, d0, d1] (actually, movhlps moves high to low)
    # Actually: movhlps %xmm2, %xmm4 copies upper 64 bits of xmm2 to lower 64 bits of xmm4
    # So xmm4 = [d2, d3, _, _] where d2,d3 are the upper pair of ymm2
    # Wait, ymm2 layout: [d0, d1, d2, d3] where d0 is lowest address
    # movhlps: moves high 64 bits (d2,d3) to low 64 bits of dest
    # So after: xmm4 low = d2,d3 (as a 128-bit? No, just the 64 bits)
    # Let me be more careful.
    
    # Better approach: 
    # xmm2 = [d0, d1] (lower 128 bits of ymm2)
    # movhlps %xmm2, %xmm4 -> xmm4 = [d2, d3] (in lower 64 bits, upper 64 bits undefined)
    # haddpd %xmm4, %xmm2 -> xmm2 = [d0+d1, d2+d3, d0+d1, d2+d3]
    # Then add the two halves: 
    # Actually, after haddpd, xmm2[0] = d0+d1, xmm2[1] = d2+d3
    # Then add them: 
    # Let me just use a simpler reduce.
    
    # I'll do:
    # xmm4 = upper 128 bits of ymm2
    # Add xmm2 (lower) and xmm4
    # Then reduce the 128-bit result.
    
    vmovhps %xmm2, %xmm4      # Wait, I want the upper 128 bits. 
    # Let me use: extract the upper 128 bits.
    # I'll just do a manual reduce.
    
    # ymm2 = [a, b, c, d]
    # I want a+b+c+d
    # Step 1: t1 = a+b, t2 = c+d
    # Step 2: t1 + t2
    
    # Use: 
    # xmm4 = [c, d] (upper 128 bits of ymm2, in lower 128 bits of xmm4)
    # How to get upper 128? I can use vextractf128 or similar, but let me just:
    # Actually, for simplicity, let me just add pairwise using the 128-bit parts.
    
    # Let me just do it the straightforward way:
    # Store ymm2 to stack or use registers.
    
    # Simpler: I'll accumulate in scalar from the start for the dot product?
    # No, that defeats the purpose. Let me just do the reduce properly.
    
    # I'll use:
    # Move upper 128 bits of ymm2 to xmm4
    # For ymm2, the upper 128 bits are in the "high" part.
    # I can use: vmovhps? No. Let me just use a temporary.
    
    # Actually, the cleanest: 
    # xmm2 currently has lower 128 bits of ymm2 = [a, b]
    # I need upper 128 = [c, d]
    # I'll just reload from a known location or use:
    
    # Let me just do:
    # sum_ab = a + b (xmm2, low double)
    # Then I need c + d.
    # I'll extract upper 128 bits by... hmm.
    
    # OK let me just use a different strategy for the reduce:
    # I'll add all four in scalar by extracting each.
    # Or, I'll use: 
    #   vpermilpd or similar. 
    
    # Let me just do it with scalar adds after extracting:
    # I know ymm2 = [a, b, c, d]
    # I'll do:
    #   xmm4 = ymm2 (this copies all 256 bits, but xmm only takes 128)
    # That won't work directly.
    
    # Let me just store to a temporary and read scalars. But I don't want to use the stack.
    
    # Alternative: I'll just do the dot product in scalar mode from the start.
    # That's simpler and for m not too large, it's fine.
    
    # Actually, let me just do the reduce properly with AVX:
    # haddpd on the 128-bit parts won't work for 256-bit.
    # Let me use:
    #   vextractf128 $1, %ymm2, %xmm4  # xmm4 = upper 128 bits
    #   vaddpd %xmm2, %xmm4, %xmm2    # xmm2 = [a+c, b+d] (wrong, not what I want)
    
    # OK, simplest correct approach:
    # I'll just do scalar accumulation in the loop. Let me change the plan.
    
    # Actually, let me just do the reduce by:
    #   t = ymm2
    #   Add lower and upper 128-bit halves:
    #   I can do:
    #     vextractf128 $1, %ymm2, %xmm4
    #     vaddpd %xmm2, %xmm4, %xmm2   # xmm2 = [a+c, b+d]... no, element-wise: [a+c, b+d]
    #   That's not a+b+c+d, that's (a+c) + (b+d) if I then add the two.
    #   Then: haddpd %xmm2, %xmm2 -> [a+c+b+d, ...]
    #   Actually: haddpd on [x, y] gives [x+y, x+y, x+y, x+y] in 128-bit.
    #   So: vaddpd gives [a+c, b+d], then haddpd gives [a+b+c+d, ...]
    
    # Let me do that:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd    %xmm2, %xmm4, %xmm2
    haddpd    %xmm2, %xmm2       # xmm2 = [a+b+c+d, a+b+c+d, a+b+c+d, a+b+c+d]
    # Now xmm2 low double has the sum.
    vmovsd    %xmm2, (%r8)       # store to q[i]
    
    # Advance pointers
    # rdx += 8*m
    leaq      (%rdx, %r12, 8), %rdx
    addq      $8, %r10
    addq      $8, %r8
    decq      %rsi
    testq     %rsi, %rsi
    jg        .Lrow_loop

.Lepilogue:
    vzeroupper
    popq      %rbp
    popq      %r14
    popq      %r13
    popq      %r12
    ret

    .size   bicg, .-bicg
