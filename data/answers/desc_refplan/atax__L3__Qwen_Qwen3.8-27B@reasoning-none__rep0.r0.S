.text
.globl atax
.type atax, @function

atax:
    # Arguments:
    #   rdi = m
    #   rsi = n
    #   rdx = A (const double *)
    #   rcx = x (const double *)
    #   r8  = y (double *)
    #   r9  = tmp (double *)
    
    # Compute n & -4 (round down to multiple of 4)
    movabs r11, -4
    and r11, rsi
    
    # Save original n in rsi for the main loop? 
    # Actually rsi is n. We need n for the scalar remainder loops.
    # Let's keep rsi as n.
    
    # --- Step 1: Clear y ---
    # Vector part: clear 4 doubles at a time
    lea r12, [r8]          # r12 points to current y position for clearing
    mov r13, r11           # r13 = end of vector part (index where j < r13)
    # Actually, let's use index-based or pointer-based.
    # Pointer-based is easier.
    # Start: y_ptr = r8
    # End:   y_ptr + 8 * r11
    
    # Clear y vector part
    vpxor ymm0, ymm0, ymm0
    lea r10, [r8]              # r10 = current y pointer
    lea r14, [r8 + r11*8]      # r14 = end pointer for vector part
.Lclear_y_vec:
    cmp r10, r14
    jae .Lclear_y_done_vec
    vmovupd ymmword [r10], ymm0
    add r10, 32
    jmp .Lclear_y_vec
.Lclear_y_done_vec:
    
    # Scalar part: clear remaining y elements
    # r10 is now at y + 8 * r11
    # End is r8 + 8 * n (rsi)
    lea r14, [r8 + rsi*8]
.Lclear_y_sca:
    cmp r10, r14
    jae .Lclear_y_done
    vmovsd ymmword [r10], ymm0
    add r10, 8
    jmp .Lclear_y_sca
.Lclear_y_done:
    
    # --- Step 2: Main loop over rows i ---
    # rdi = m (row count)
    # rdx = A pointer (current row start)
    # r9 = tmp pointer (current element)
    # rsi = n
    
    test rdi, rdi
    jle .Ldone
    
    # Main loop
.Lrow_loop:
    # a. Compute s = dot(A[i], x)
    # s is in ymm0
    vpxor ymm0, ymm0, ymm0
    
    # Vector dot product part
    lea r12, [rdx]             # r12 = A[i] pointer
    lea r13, [rdx + r11*8]     # r13 = end of vector part of A row
    lea r15, [rcx]             # r15 = x pointer
    # We need x pointer to advance in parallel with A pointer
    # Let's use r12 for A, r15 for x.
    
    # Actually, let's just iterate.
    # We need to load A[i][j..j+3] and x[j..j+3]
    # Multiply and add to accumulator ymm0.
    
    # Setup pointers for vector dot
    lea r12, [rdx]              # A row ptr
    lea r15, [rcx]              # x ptr
    
    # End of vector part: r12 < rdx + 8*r11
    lea r13, [rdx + r11*8]
    
.Ldot_vec:
    cmp r12, r13
    jae .Ldot_sca
    vmovupd ymm1, ymmword [r12]      # A[i][j..j+3]
    vmovupd ymm2, ymmword [r15]      # x[j..j+3]
    vmulpd  ymm3, ymm1, ymm2         # products
    vaddpd  ymm0, ymm0, ymm3         # accumulate
    add r12, 32
    add r15, 32
    jmp .Ldot_vec
.Ldot_sca:
    
    # Horizontal reduction of ymm0 to get sum in lower double
    # ymm0 contains 4 partial sums.
    # Add upper 128 bits to lower 128 bits
    vmovhps xmm1, ymm0              # upper 128 bits of ymm0 into xmm1
    # But vmovhps works on 128-bit ops. For ymm, we can do:
    # Actually, simpler: extract and add.
    # Or use vextractf128? That's AVX2. The plan says AVX allowed.
    # Let's stick to basic AVX instructions if possible, or use scalar moves.
    
    # Move ymm0 to xmm0 (low) and xmm1 (high) is not direct.
    # Let's do:
    # ymm0: [s0, s1, s2, s3]
    # We want s0+s1+s2+s3.
    
    # Extract high 128 bits
    # In AVX, vmovhps can move from YMM to XMM?
    # Syntax: vmovhps xmm_dest, xmm_source1, xmm_source2 (legacy)
    # Or vmovhpd?
    # Let's use vextractf128 if AVX2 is assumed. The prompt says "AVX and AVX2".
    # So vextractf128 is fine.
    
    vextractf128 xmm1, ymm0, 1    # xmm1 = high 128 bits of ymm0 (s2, s3)
    vaddpd xmm0, xmm0, xmm1       # xmm0 = (s0+s2, s1+s3)
    
    # Now add upper 64 bits of xmm0 to lower 64 bits
    vmovshdup xmm2, xmm0          # xmm2 = (s0+s2, s0+s2) -- wait, no.
    # vmovshdup duplicates upper 64 bits.
    # xmm0: [low= s0+s2, high= s1+s3]
    # vmovshdup xmm2, xmm0 => xmm2: [s1+s3, s1+s3]
    vaddpd xmm0, xmm0, xmm2       # xmm0: [ (s0+s2)+(s1+s3), ... ]
    # The result is in the lower 64 bits of xmm0, which is ymm0.
    
    # b. Store s to tmp[i] (r9)
    vmovsd ymmword [r9], ymm0
    
    # c. Update y[j] += A[i][j] * s
    # Load s from memory to broadcast? Or just use ymm0.
    # ymm0 holds s in the low lane, garbage in others (but we just computed it, so it's valid double in low 64 bits).
    # We need to broadcast s to all 4 lanes to multiply with A row elements.
    vbroadcastsd ymm3, ymmword [r9]   # Broadcast s to all 4 lanes
    
    # Vector update part
    lea r12, [rdx]              # A row ptr
    lea r13, [rdx + r11*8]      # End of vector part
    lea r15, [r8]               # y ptr
    
.Lupdate_vec:
    cmp r12, r13
    jae .Lupdate_sca
    vmovupd ymm1, ymmword [r12]       # A[i][j..j+3]
    vmulpd  ymm4, ymm1, ymm3          # A[i][j..j+3] * s
    vmovupd ymm2, ymmword [r15]       # y[j..j+3]
    vaddpd  ymm5, ymm2, ymm4          # y + A*s
    vmovupd ymmword [r15], ymm5       # Store back to y
    add r12, 32
    add r15, 32
    jmp .Lupdate_vec
.Lupdate_sca:
    
    # Scalar update part
    # r12 is at A row + 8*r11
    # r15 is at y + 8*r11
    # End is rdx + 8*rsi (end of row) and r8 + 8*rsi (end of y)
    
.Lupdate_sca_loop:
    cmp r12, r13
    jae .Lend_update
    # Wait, r13 is set to end of *vector* part.
    # For scalar part, we need to go up to end of row (8*rsi).
    # Let's recalculate end pointer.
    
    # Actually, in the vector loop, r12 and r15 advanced together.
    # Now we need to continue until r12 >= rdx + 8*rsi.
    lea r13, [rdx + rsi*8]      # r13 is now end of row
    
.Lupdate_sca_cont:
    cmp r12, r13
    jae .Lend_update
    vmulsd  xmm4, xmmword [r12], xmm0  # A[i][j] * s (scalar multiply)
    vaddsd  xmm5, xmmword [r15], xmm4  # y[j] + product
    vmovsd  xmmword [r15], xmm5        # Store back
    add r12, 8
    add r15, 8
    jmp .Lupdate_sca_cont
.Lend_update:
    
    # d. Advance pointers and loop counter
    add rdx, rsi, 1              # rdx += 8 * n ? No.
    # rsi is n. We need to add 8 * n bytes.
    # imul or shift?
    # n is in rsi. 8*n = rsi << 3.
    # But we need to add to rdx.
    # lea rdx, [rdx + rsi*8]
    lea rdx, [rdx + rsi*8]
    add r9, 8
    dec rdi
    jne .Lrow_loop
    
.Ldone:
    vzeroupper
    ret

.size atax, .-atax
