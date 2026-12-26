    .text
    .globl trmv
    .type trmv, @function
trmv:
    # Inputs: rdi=n, rsi=L, rdx=x, rcx=y
    mov     r12, rdx         # r12 = x
    mov     r13, rcx         # r13 = y
    mov     r15, rdi         # r15 = n
    mov     r14, rdi         # r14 = 8*n
    imul    r14, r14, 8
    xor     r8, r8           # r8 = i = 0
    mov     rsi, rsi         # rsi = L (current row)

.L_row_loop:
    cmp     r8, r15
    jge     .L_done

    # i = r8, number of valid entries = i+1
    lea     r10, [r8 + 1]    # r10 = i+1
    # Vector part: up to (i+1) & ~3 entries
    and     r11, r10, -4     # r11 = (i+1) & ~3
    # Clear ymm0
    vzeroupper
    vxorps  ymm0, ymm0, ymm0

    # Vector loop: j from 0 to r11-1, step 4
    # rsi = pointer to L[i][0]
    # r12 = x
    xor     r9, r9           # r9 = j = 0

.L_vec_loop:
    cmp     r9, r11
    jge     .L_scalar_part

    vmovupd ymm1, 0(rsi, r9, 8)    # L[i][j..j+3]
    vmulpd  ymm1, ymm1, 0(r12, r9, 8)  # * x[j..j+3]
    vaddpd  ymm0, ymm0, ymm1

    add     r9, 4
    jmp     .L_vec_loop

.L_scalar_part:
    # Reduce ymm0 to scalar
    # Extract lower 64-bit
    vmovsd  xmm1, ymm0
    # Horizontal add: ymm0 has [s0, s1, s2, s3] in xmm
    # Move upper to tmp and add
    # Actually after vmulpd/vaddpd, ymm0 has 4 doubles.
    # Let's do:
    # xmm1 = lower 64 bits of ymm0
    # We need to sum all 4 lanes.

    # Simpler: use vpermilpd or manual extraction
    # Let me use:
    # xmm0 = ymm0 (lower 128 bits has 2 doubles)
    # Actually let me just do scalar additions from memory or use movsd.

    # Better approach: extract all 4 doubles and add
    # But that's slow. Let's use:
    # Move ymm0 to xmm0 (low 128), then use vextractf128 for high
    # Or just do it with 2 moves.

    # Actually, for correctness and simplicity:
    # After vector part, ymm0 contains 4 partial sums.
    # We need scalar sum of all 4.

    # Use:
    #   movsd xmm0, [ymm0+0]   -> can't do directly
    # Let's use:
    #   vextractf128 xmm1, ymm0, 1   # high 128 bits
    #   vaddpd xmm0, xmm0, xmm1      # sum the two 128-bit halves
    #   Then add upper 64-bit of xmm0

    # First get lower 128 bits into xmm0
    vmovsd  xmm0, ymm0           # Lower 64 bits -> xmm0
    # Get the other three:
    # Let me use a different approach: store to stack or use permute.

    # Simpler: just extract all 4 with 4 movsds into scalar and add.
    # But that requires stack space.

    # Alternative: use vpermilpd to rearrange, then add.
    # For 256-bit:
    # ymm0 = [a, b, c, d]
    # Permute to [a, b, a, b] and [c, d, a, b] then add? No.

    # Let's just do it simply:
    # Store ymm0 to stack, then do 4 scalar adds.
    # Or use:
    #   movapd  xmm0, [rsp+0]   # not available

    # OK, let me use a small stack area.
    # But we need to align stack.

    # Actually, let me reconsider. The vector part processes at most 4 doubles at a time
    # but the vector loop processes in chunks of 4. The ymm0 accumulator has 4 lanes.
    # After the vector loop, we need to sum all 4 lanes into one scalar.

    # Efficient method:
    #   vmovupd xmm1, ymm0          # low 128 bits: [a, b]
    #   vextractf128 xmm1, ymm0, 1  # This doesn't work that way

    # Let me use:
    #   vpermilpd ymm1, ymm0, 0x10  # [b, a, d, c] ? Not sure.

    # Simplest reliable method: use movsd 4 times from a stack temp.
    # But let's avoid stack.

    # Use:
    #   vmovsd xmm0, ymm0       # a
    #   vextractf128 ymm1, ymm0, 1  # no, ymm0 is the accumulator

    # I'll just spill to stack. We have room.
    sub     rsp, 32             # 4 doubles * 8 = 32 bytes
    vmovupd [rsp], ymm0         # store all 4 doubles

    # Now scalar additions
    vmovsd  xmm0, 0(rsp)
    vmovsd  xmm1, 8(rsp)
    vaddsd  xmm0, xmm0, xmm1
    vmovsd  xmm1, 16(rsp)
    vaddsd  xmm0, xmm0, xmm1
    vmovsd  xmm1, 24(rsp)
    vaddsd  xmm0, xmm0, xmm1

    # Now xmm0 has the sum of the vector part
    add     rsp, 32

    # Scalar part: j from r9 (which is r11) to i (r8)
    # r9 currently = r11 (first non-vector entry)
    # r8 = i
    # L[i][j] is at rsi + 8*j
    # x[j] is at r12 + 8*j

.L_scalar_loop:
    cmp     r9, r8
    jg      .L_store_result

    vmovsd  xmm1, 0(rsi, r9, 8)   # L[i][j]
    vmulsd  xmm1, xmm1, 0(r12, r9, 8)  # * x[j]
    vaddsd  xmm0, xmm0, xmm1
    inc     r9
    jmp     .L_scalar_loop

.L_store_result:
    vmovsd  0(r13, r8, 8), xmm0   # y[i] = sum

    # Advance row pointer
    add     rsi, r14              # rsi += 8*n
    inc     r8
    jmp     .L_row_loop

.L_done:
    vzeroupper
    ret
    .size trmv, .-trmv
    .end
