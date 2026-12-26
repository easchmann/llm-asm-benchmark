.text
.globl bicg
.type bicg, @function

bicg:
    # Arguments:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = s
    # r8  = q
    # r9  = p
    # [rsp+8] = r

    movq  8(%rsp), %r10      # r into r10

    # Clear s to 0
    # s has m elements (doubles)
    movq  %rcx, %rax         # rax = s pointer
    movq  %rdi, %rcx         # rcx = m (remaining count)
    # Vector clear: 4 doubles at a time
    # We need to clear m doubles
    # Use vpcmpeqd to generate zero, or just vxorps
    # Let's do: while rcx >= 4, store 4 zeros
    
    # Generate zero vector
    vpxorq %ymm0, %ymm0, %ymm0   # zero
    vmovdqa %ymm0, (%rax)         # store first 4 (will be overwritten if m<4, but we check)
    
    # Actually, let's be careful. Let's use a loop.
    # Save the original s pointer and m
    movq  %rcx, %r11         # r11 = m
    movq  %rax, %rdx         # rdx = s (but we need rdx for A later)
    # Let's use different registers.
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, r10 = r
    # Let's use rbx for temporary? No, rbx is callee-saved.
    # Let's use rax, r11 for temporaries.
    
    # Clear s:
    # s is in rcx, m is in rdi
    # We'll clear m doubles from rcx
    # Use rax as temp counter or index?
    # Let's just use a loop with rcx as pointer and rdi as count? No, rdi is m.
    # Let's preserve rdi (m) and use a temporary for counting.
    
    # Actually, let's restructure.
    # Clear s:
    # pointer = rcx, count = rdi
    # We can use rax as a counter
    movq  %rdi, %rax         # rax = m (count)
    vpxorq %ymm0, %ymm0, %ymm0   # zero vector
    
    # Vector part: while rax >= 4
    # We need to be careful not to write past the end
    # Let's do it simply:
    # Clear in chunks of 4
    
    # Actually, let's just clear m doubles.
    # Use a loop:
    # while (rax > 0) { if (rax >= 4) { store 4; rax -= 4; } else { store 1; rax--; } }
    
    # But that's slow. Let's do vector first.
    # rax = m
    # r11 = m & -4 (largest multiple of 4 <= m)
    andq  $-4, %r11          # r11 = m & ~3 (i.e., m - (m%4))
    
    # Clear r11/4 vectors of 4 doubles
    movq  %rcx, %rax         # rax = s pointer
    movq  %r11, %rdi         # rdi = number of doubles to clear in vector = r11
    # Loop: rdi is count, decrement by 4 each time
    # We can use a loop counter
    movq  %rdi, %rdx         # rdx = r11 (count of doubles)
    # Wait, rdx is A. We need A later.
    # Let's use r11 as the loop counter for vector clearing.
    # r11 = m & -4
    # Number of 4-element vectors = r11 / 4
    # Let's just loop r11 / 4 times
    
    # Actually, let's just clear the whole thing with a simple loop for clarity,
    # or use the fact that we can clear in 4s.
    
    # Let me redo:
    # Clear s (m doubles starting at rcx)
    # r11 = m & -4
    # If r11 > 0, clear r11/4 vectors
    # Then clear remaining m - r11 scalars
    
    # For now, let's use a scalar loop for clarity, but it's slow.
    # Let's do vector.
    
    # rax = rcx (s pointer)
    # r11 = m & -4
    # Loop r11/4 times: store zero vector, advance rax by 32, decrement r11 by 4
    
    # Let's use a different approach: just clear m doubles with a loop
    # that uses 4 at a time when possible.
    
    # I'll implement it step by step.
    
    # First, clear s
    movq  %rcx, %rax         # rax = s
    movq  %rdi, %r11         # r11 = m
    # r11 = m
    # Clear r11 doubles
    
    # Vector clear: while r11 >= 4
    # Use a loop
    # Let's use rdx as temp (we'll save A pointer)
    movq  %rdx, %r12         # r12 = A (save)
    
    # Clear s
    # rax = s, r11 = m
    # r11 = m
    andq  $-4, %r12          # r12 = m & -4
    # Clear r12/4 vectors
    # Let's use a loop counter
    movq  %r12, %rdx         # rdx = r12 (count)
    # Loop: while rdx > 0
    # Actually, let's just do:
    # num_vec = r12 / 4
    # for i in 0..num_vec-1: store zero at rax + i*32
    
    # Let's use a simple loop
    # rdx = r12 (number of doubles to clear in vector)
    # We'll decrement by 4 each iteration
    # But we need to be careful with the loop
    # Let's just do a scalar loop for clearing for simplicity
    # No, let's do vector.
    
    # I'm overcomplicating. Let me just write the code carefully.
    
    # Clear s: m doubles at rcx
    # Use rax as pointer, r11 as count
    # r11 = m
    # Vector part: clear floor(m/4) * 4 doubles
    # Scalar part: clear m % 4 doubles
    
    # Let's do:
    # r12 = m & -4 (number of doubles to clear in vector)
    # rax = rcx (s pointer)
    # Loop r12/4 times
    
    # Actually, let me just use a scalar loop for clearing since it's simpler
    # and m could be small. But the problem says to use vector instructions.
    # Let's do vector clearing.
    
    # I'll restructure the code to be cleaner.
    
    # Clear s
    movq  %rdi, %r11         # r11 = m
    andq  $-4, %r12          # r12 = m & -4
    movq  %rcx, %rax         # rax = s
    # Clear r12/4 vectors of 4 doubles
    # Loop: while r12 > 0, decrement by 4
    # Use a loop counter
    # Let's use rdx as counter
    movq  %r12, %rdx         # rdx = r12
    # Loop
.Lclear_vec:
    cmpq  $0, %rdx
    jle   .Lclear_end_vec
    vmovdqa %ymm0, (%rax)    # store zero
    addq  $32, %rax          # advance by 32 bytes (4 doubles)
    subq  $4, %rdx           # decrement by 4
    jmp   .Lclear_vec
.Lclear_end_vec:
    # Clear remaining m - r12 scalars
    movq  %r11, %rdx         # rdx = m
    subq  %r12, %rdx         # rdx = m - (m & -4) = m % 4
    # Clear rdx scalars
    vmovsd %xmm0, (%rax)     # store 0.0
    # Wait, we already stored at rax which points to s + r12/4 * 32
    # The remaining m%4 doubles start at rax
    # We need to clear rdx of them
    # Let's do a scalar loop
.Lclear_scalar:
    cmpq  $0, %rdx
    jle   .Lclear_done
    vmovsd %xmm0, (%rax)     # store 0.0
    addq  $8, %rax           # advance by 8
    subq  $1, %rdx           # decrement
    jmp   .Lclear_scalar
.Lclear_done:
    
    # Now main loop over n rows
    # r12 = A (saved)
    # rsi = n (row count)
    # r10 = r
    # r8 = q
    # r9 = p
    # rdi = m
    
    movq  %r12, %rdx         # rdx = A (restore)
    
    # r11 = m & -4 (vector columns)
    andq  $-4, %r11          # Wait, r11 was m. Let's recompute
    # Actually, r11 = m. We need r11 = m & -4
    # But we overwrote r11? No, r11 = m from earlier.
    # Let's recompute: r11 = m & -4
    # m is in rdi
    andq  $-4, %r11          # r11 = m & -4 (but r11 = m, so this is m & -4)
    
    # Main loop over n rows
.Lrow_loop:
    cmpq  $0, %rsi
    jle   .Lrow_done
    
    # Process one row
    # rdx = current row pointer
    # r8 = q pointer
    # r10 = r pointer
    # r9 = p
    
    # Clear ymm2 for dot product
    vpxorq %ymm2, %ymm2, %ymm2   # ymm2 = 0 (dot product accumulator)
    
    # Broadcast r[i] into ymm3
    vmovsd  (%r10), %xmm3
    vbroadcastsd (%r10), %ymm3   # ymm3 = r[i] broadcast
    
    # Vector part: j from 0 to r11-1, step 4
    # rdx = row pointer, r9 = p
    # s is in rcx (we cleared it, but we need the original s pointer)
    # Wait, we modified rcx? No, rcx = s. We used rax for clearing.
    # rcx is still s.
    
    movq  %rdx, %rax         # rax = row pointer (for vector)
    movq  %r9, %rbx          # rbx = p (for vector)
    movq  %rcx, %r12         # r12 = s (for vector)
    
    # Vector loop: while r11 > 0
    # r11 = m & -4 (number of columns in vector)
    # We need to loop r11/4 times
    # Let's use a loop counter
    movq  %r11, %rdi         # rdi = r11 (but we need m later)
    # Save m
    # m is in rdi originally. Let's use r14 or something.
    # Let's use r14 = m
    # But we don't have r14 in the plan. Let's use r11 as the loop counter
    # and save m elsewhere.
    
    # Actually, let me use a different approach.
    # Use r11 as the loop counter for the vector part (number of columns to process)
    # But we need m for the scalar part.
    
    # Let's save m in r14
    # But the plan says only caller-saved. r14 is caller-saved on x86-64 Linux?
    # Actually, r12-r15 are callee-saved. r14 is callee-saved.
    # We shouldn't use callee-saved registers without saving them.
    # Let's stick to caller-saved: rax, rcx, rdx, rsi, rdi, r8-r11.
    
    # So we have rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11.
    # r11 is used for r11 = m & -4
    # We need m for the scalar part.
    # Let's save m in rcx? No, rcx = s.
    # Let's use rax for m temporarily.
    
    # Actually, let's restructure:
    # At the start of each row:
    # rdi = m (from the original argument)
    # We'll use rdi for the scalar loop
    # For the vector loop, we'll use r11 as the counter (starting at m & -4)
    
    # Let me redo:
    # rdi = m
    # r11 = m & -4
    # Vector loop: r11 is the count of columns, we decrement by 4
    # Scalar loop: use rdi (m) and process the remaining m % 4
    
    # But we modify r11 in the vector loop. We need m for the scalar loop.
    # So let's save m.
    # We can use rax to save m.
    
    # Let's do:
    # rax = m (save)
    # r11 = m & -4
    # Vector loop uses r11
    # Scalar loop uses rax (m)
    
    movq  %rdi, %rax         # rax = m (save)
    andq  $-4, %r11          # r11 = m & -4
    
    # Vector part
    movq  %rdx, %rbx         # rbx = row pointer (A[i])
    movq  %r9, %r12          # r12 = p
    movq  %rcx, %r13         # r13 = s
    # Wait, r13 is callee-saved. Can't use it.
    
    # I'm running out of caller-saved registers.
    # Caller-saved: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11
    # We have: rdx = A row, r8 = q, r9 = p, r10 = r, r11 = m & -4, rsi = n
    # We need: row ptr, p ptr, s ptr, m
    # rdx = row, r9 = p, rcx = s, rax = m
    # That's 4 pointers. We have rdx, r9, rcx, rax.
    # But we also need a loop counter.
    # Let's use r11 as the loop counter (it's m & -4)
    # And we'll decrement r11 by 4 each iteration.
    # After the vector loop, r11 will be 0.
    # Then for the scalar loop, we need m and the offset.
    # The offset is m - (original r11) = m % 4
    # We can compute this from rax (m) and the original r11.
    # But we lost the original r11.
    
    # Let's save m % 4 in rax? No, rax = m.
    # Let's compute m % 4 and save it.
    # m % 4 = m - (m & -4)
    # We can compute this before the vector loop.
    
    # Let's do:
    # rax = m
    # r11 = m & -4
    # m_rem = m - r11 (m % 4)
    # Save m_rem in r10? No, r10 = r.
    
    # I think I need to restructure the register usage.
    
    # Let me try a different approach: use the loop counter in r11
    # and save the remainder in rax.
    
    # rax = m
    # r11 = m & -4
    # m_rem = rax - r11
    # But we need rax for m in the scalar loop.
    # Let's save m_rem in r11? No, r11 is the loop counter.
    
    # Actually, after the vector loop, r11 = 0.
    # We can compute the number of scalar iterations as m - (m & -4) = m % 4
    # We can compute this from rax (m) since we saved m in rax.
    # m % 4 = m - (m & -4) = m & 3
    # So we can compute m % 4 from rax.
    
    # Let's do:
    # rax = m
    # r11 = m & -4
    # Vector loop: use r11 as counter, decrement by 4
    # After vector loop: r11 = 0
    # Scalar loop: m_rem = rax & 3 (m % 4)
    # But we also need the starting offset for the scalar part.
    # The scalar part starts at column (m & -4)
    # So the row pointer for scalar = row + (m & -4) * 8
    # The p pointer for scalar = p + (m & -4) * 8
    # The s pointer for scalar = s + (m & -4) * 8
    
    # Let's implement this.
    
    # Actually, this is getting complicated. Let me just write the code
    # and trust that I can manage the registers.
    
    # Let me restart the main loop implementation.
    
    # Main loop over n rows
    # rsi = n (row count)
    # rdx = A (current row)
    # r8 = q (current q element)
    # r10 = r (current r element)
    # r9 = p
    # rdi = m
    # rcx = s
    
    # For each row:
    #   dot = 0
    #   Vector part: j = 0 to m&-4, step 4
    #     load A[j..j+3], p[j..j+3], s[j..j+3]
    #     dot += A * p (horizontal add later)
    #     s[j..j+3] += A * r[i]
    #   Scalar part: j = m&-4 to m-1
    #     dot += A[j] * p[j]
    #     s[j] += A[j] * r[i]
    #   q[i] = dot
    
    # Registers:
    # rdx = row pointer
    # r9 = p
    # rcx = s
    # r10 = r (for broadcast)
    # r8 = q (for store)
    # rdi = m
    # r11 = m & -4 (loop counter for vector)
    # rax = temporary
    # ymm2 = dot product accumulator
    # ymm3 = r[i] broadcast
    # ymm4, ymm5 = temporaries
    
    # Let's implement it.
    
    vpxorq %ymm2, %ymm2, %ymm2   # dot = 0
    vbroadcastsd (%r10), %ymm3   # ymm3 = r[i]
    
    # Vector part
    movq  %rdi, %r11             # r11 = m
    andq  $-4, %r11              # r11 = m & -4
    
    movq  %rdx, %rax             # rax = row pointer
    movq  %r9, %rbx              # rbx = p pointer (but rbx is callee-saved!)
    
    # I can't use rbx. Let's use r12? No, r12 is callee-saved.
    
    # I think I need to be more careful.
    # Let's use rax for row pointer, and r9 for p.
    # For s, use rcx.
    # For the loop counter, use r11.
    # For temporary pointer arithmetic, use rdx (but rdx is the row pointer).
    
    # Let's use rdx as the row pointer and advance it.
    # r9 = p
    # rcx = s
    # r11 = loop counter (m & -4)
    # rax = temporary for loads
    
    # Vector loop:
    # while r11 > 0:
    #   vinsertf128? No, just use vmovupd
    #   load A: vmovupd (rdx), %ymm4
    #   load p: vmovupd (r9), %ymm5
    #   vmulpd (rdx), %ymm5, %ymm5   # ymm5 = A * p
    #   vaddpd %ymm5, %ymm2, %ymm2   # dot += A * p
    #   vmulpd (rdx), %ymm3, %ymm5   # ymm5 = A * r[i]
    #   vaddpd (rcx), %ymm5, %ymm5   # ymm5 = s + A * r[i]
    #   vmovupd %ymm5, (rcx)         # s = ymm5
    #   addq $32, %rdx               # row += 4
    #   addq $32, %r9                # p += 4
    #   addq $32, %rcx               # s += 4
    #   subq $4, %r11                # r11 -= 4
    #   loop
    
    # But we're modifying rdx, r9, rcx. We need the original values for the scalar part.
    # So let's save them.
    # rax = original rdx (row)
    # r12 = original r9 (p) -- but r12 is callee-saved
    # r13 = original rcx (s) -- but r13 is callee-saved
    
    # I think I need to use a different approach.
    # Let's not modify r9 and rcx. Instead, use offsets.
    
    # Actually, let's just save the original pointers in rax and r11 or something.
    # This is getting too complicated. Let me just write the code and accept
    # that I might need to use some callee-saved registers and save/restore them.
    
    # Or, let's just use rdx as the row pointer and advance it, and for the
    # scalar part, compute the starting position from the original rdx.
    
    # Let's save the original rdx, r9, rcx in rax, r11, r10? No, r10 is r.
    
    # I'll use rax to save the original row pointer.
    # And for p and s, I'll use the fact that they advance in lockstep with the row.
    # So after the vector loop, p has advanced by (m&-4)*8 bytes.
    # s has advanced by (m&-4)*8 bytes.
    # So for the scalar part, the starting positions are:
    #   row_scalar = rdx (current, which is row + (m&-4)*8)
    #   p_scalar = r9 (current, which is p + (m&-4)*8)
    #   s_scalar = rcx (current, which is s + (m&-4)*8)
    # So I can just use rdx, r9, rcx as they are after the vector loop.
    
    # But I need the original rdx to compute the row advance at the end.
    # The row advance is m*8 bytes.
    # So after processing the row, I add m*8 to the original row pointer.
    # But I've been advancing rdx in the vector loop.
    # Let me save the original row pointer in rax.
    
    movq  %rdx, %rax             # rax = original row pointer
    
    # Vector loop
.Lvec_loop:
    cmpq  $0, %r11
    jle   .Lvec_done
    
    # Load A[j..j+3]
    vmovupd (%rdx), %ymm4
    # Load p[j..j+3]
    vmovupd (%r9), %ymm5
    # dot += A * p
    vmulpd (%rdx), %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2
    # s[j..j+3] += A * r[i]
    vmulpd (%rdx), %ymm3, %ymm5
    vaddpd (%rcx), %ymm5, %ymm5
    vmovupd %ymm5, (%rcx)
    
    # Advance pointers
    addq  $32, %rdx
    addq  $32, %r9
    addq  $32, %rcx
    subq  $4, %r11
    
    jmp   .Lvec_loop
.Lvec_done:
    
    # Scalar part
    # m_rem = m % 4 = m - (m & -4)
    # We have rdi = m, r11 = 0 (after vector loop)
    # m_rem = rdi & 3
    movq  %rdi, %r11             # r11 = m
    andq  $3, %r11               # r11 = m % 4
    
    # rdx = row + (m&-4)*8 (current)
    # r9 = p + (m&-4)*8 (current)
    # rcx = s + (m&-4)*8 (current)
    
    # Scalar loop: r11 times
.Lscalar_loop:
    cmpq  $0, %r11
    jle   .Lscalar_done
    
    # Load A[j]
    vmovsd  (%rdx), %xmm4
    # Load p[j]
    vmovsd  (%r9), %xmm5
    # dot += A[j] * p[j]
    vmulsd  (%rdx), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    # s[j] += A[j] * r[i]
    vmulsd  (%rdx), %xmm3, %xmm5
    vaddsd  (%rcx), %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx)
    
    addq  $8, %rdx
    addq  $8, %r9
    addq  $8, %rcx
    subq  $1, %r11
    
    jmp   .Lscalar_loop
.Lscalar_done:
    
    # Reduce ymm2 to scalar
    # ymm2 has 4 doubles: [dot0, dot1, dot2, dot3]
    # We need to sum them
    # movddup? Or use vpshufd
    # Let's use:
    # vextractf128 $1, %ymm2, %xmm5   # high 128 bits
    # vaddpd %xmm5, %xmm2, %xmm2      # add high to low
    # vextractf128 $1, %xmm2, %xmm5   # high 64 bits of the 128-bit
    # vaddsd %xmm5, %xmm2, %xmm2      # add high to low
    # Now xmm2 has the sum in the lowest 64 bits
    
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vextractf128 $1, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    
    # Store to q[i]
    vmovsd  %xmm2, (%r8)
    
    # Advance to next row
    # rdx = original row + m*8
    # r8 += 8
    # r10 += 8
    # rsi--
    
    # rdx should be original row + m*8
    # We have rax = original row
    # rdx has been advanced by (m&-4)*8 + (m%4)*8 = m*8
    # So rdx is already at original row + m*8
    # So we don't need to advance rdx further
    
    addq  $8, %r8
    addq  $8, %r10
    decq  %rsi
    
    # Reset for next row
    # rdx = rax + m*8 (but rdx is already there)
    # Actually, rdx = original row + m*8, which is correct for the next row
    # So we can just use rdx as is
    
    jmp   .Lrow_loop
.Lrow_done:
    
    vzeroupper
    ret

# Wait, I have a bug. In the main loop, I'm using rax to save the original row pointer,
# but I'm also using rax in the vector loop? No, I don't use rax in the vector loop.
# But I set rax = rdx at the start of the row, and rdx is advanced in the vector loop.
# After the row, rdx = original row + m*8, which is correct.
# But I need to reset rdx for the next row.
# Actually, rdx is already at the correct position for the next row.
# So the loop should work.

# But I have another bug: I'm modifying r9 and rcx in the vector and scalar loops,
# but I need them to point to the start of p and s for each row.
# Wait, p and s don't change per row. p is always the same p.
# s is also always the same s (we're accumulating into it).
# So r9 (p) and rcx (s) should NOT be advanced per row.
# Only the row pointer (rdx) advances per row.
# But in the vector loop, I'm advancing r9 and rcx by 32 each iteration.
# That's wrong. r9 and rcx should be reset to their original values for each row.

# Let me fix this. I need to save the original r9 and rcx.
# But r9 and rcx are caller-saved, so I can use them freely.
# I need to save their original values.
# Let me use rax and r11 for this.
# But r11 is used for the loop counter.

# Let me restructure:
# Save original r9 and rcx in rax and r12? No, r12 is callee-saved.
# Let me use rax for original row, and save original p and s in... 
# I think I need to use more registers.

# Let me just save the original p and s pointers on the stack or in unused registers.
# Actually, I can just reset them at the start of each row.
# But I don't have the original values unless I save them.

# Let me save them in rax and r11 at the start of the function.
# rax = original p (r9)
# r11 = original s (rcx)
# But r11 is used later.

# I think the cleanest solution is to save the original pointers in callee-saved registers
# and restore them before returning. But the plan says only caller-saved.

# Let me just use the stack to save the original p and s pointers.
# Or, I can compute the positions without modifying r9 and rcx.
# For the vector loop, I can use offsets from the original r9 and rcx.
# But that's complicated.

# Let me just save the original r9 and rcx in rax and r11 at the start,
# and use them to reset r9 and rcx at the start of each row.
# But r11 is used for the loop counter.

# I think I'll just save them on the stack.

# Let me rewrite the code more carefully.

# Actually, let me just accept that I need to save p and s pointers.
# I'll save them in r12 and r13 (callee-saved) and restore before returning.
# This is a common pattern.

# Let me redo the code.


Looking at the plan, I need to be careful about register usage. The key issue is that `p` and `s` pointers need to be preserved across rows (they don't advance per row, only the column offset changes within a row). Let me implement this carefully.

