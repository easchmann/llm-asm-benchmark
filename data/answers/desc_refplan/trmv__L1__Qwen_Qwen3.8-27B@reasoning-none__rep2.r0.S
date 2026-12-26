.text
.globl trmv
.type trmv, @function

trmv:
    # rdi = n
    # rsi = L (row-major, n x n)
    # rdx = x (n doubles)
    # rcx = y (n doubles, output)

    # Save rdi (n) to a callee-saved? No, n is in rdi (caller-saved).
    # We need to keep n available. Let's use r12 for n? 
    # Actually, all input registers are caller-saved. We can use them freely.
    # Let me use r12 = n (to preserve it), and use rdi for loop var if needed.
    # Actually, let's just use rdi for n throughout, since we don't need the original rdi for anything else
    # but we need to be careful. Let me use:
    # r12 = n
    # rsi = L row pointer (will be modified)
    # rdx = x pointer
    # rcx = y pointer
    # r8 = i (row index)
    # r9 = j (column index within vector part)
    
    mov r12, rdi       # r12 = n
    mov r8, 0          # i = 0
    
.row_loop:
    cmp r8, r12
    jae .done_all_rows
    
    # rsi points to L[i][0], i.e., L + 8*n*i
    # We need to compute the partial sum for row i: sum_{j=0}^{i} L[i][j] * x[j]
    
    # Vector part: process 4 doubles at a time for j < i+1 and j is multiple of 4
    # r11 = i + 1, but we want the largest multiple of 4 <= i+1
    # Let's use r9 as the number of vector elements to process (in units of 4)
    # Actually, let me use:
    # r9 = (i+1) / 4 * 4  (number of elements in vector part)
    # Or better: r9 = i+1, then r11 = r9 & ~3 (largest multiple of 4 <= r9)
    
    lea r9, [r8 + 1]   # r9 = i + 1
    mov r11, r9
    and r11, -4        # r11 = largest multiple of 4 <= i+1
    
    # rsi currently points to L[i][0]
    # rdx points to x[0]
    # We'll use r13 as a temporary pointer for the vector loop
    # Actually, let's use rsi directly and adjust it
    
    # Vector loop: for j from 0 to r11-1, step 4
    # ymm0 = 0
    vpxor ymm0, ymm0, ymm0
    
    mov r13, rsi       # r13 = L[i][0]
    mov r14, rdx       # r14 = x[0]
    mov r9, 0          # j = 0 (index, in elements)
    
    # We need to loop while j < r11
    # r9 is j (0, 4, 8, ...)
    
    .vec_loop:
    cmp r9, r11
    jge .vec_done
    
    # Load L[i][j..j+3] from r13
    vmovupd ymm1, [r13]
    # Load x[j..j+3] from r14
    vmulupd ymm1, ymm1, [r14]
    # Accumulate
    vaddpd ymm0, ymm0, ymm1
    
    # Advance
    lea r13, [r13 + 32]   # +4 doubles = 32 bytes
    lea r14, [r14 + 32]
    add r9, 4
    
    jmp .vec_loop
    
.vec_done:
    # Now ymm0 contains sum of L[i][j]*x[j] for j=0,1,2,3,4,5,6,7,... up to r11-1
    # But wait, this is wrong! ymm0 has 4 independent partial sums.
    # We need to reduce ymm0 to a single scalar.
    
    # Horizontal reduction of ymm0
    # ymm0 = [s0, s1, s2, s3]
    # We need s0 + s1 + s2 + s3
    
    # Extract low 128 bits
    vmovloapiq xmm1, ymm0     # low 128 bits of ymm0
    # Hmm, let me think about this more carefully.
    
    # ymm0 has lanes: [d0, d1, d2, d3] where each is a partial sum of 4 products
    # Actually no - vmulupd and vaddpd operate element-wise, so:
    # ymm0[0] = sum of L[i][0]*x[0], L[i][4]*x[4], L[i][8]*x[8], ...
    # Wait, no! Each iteration of the vector loop adds 4 elements to the corresponding lanes.
    # So after processing j=0: ymm0[k] += L[i][k]*x[k] for k=0,1,2,3
    # After processing j=4: ymm0[k] += L[i][k+4]*x[k+4] for k=0,1,2,3
    # So ymm0[0] = L[i][0]*x[0] + L[i][4]*x[4] + L[i][8]*x[8] + ...
    # ymm0[1] = L[i][1]*x[1] + L[i][5]*x[5] + L[i][9]*x[9] + ...
    # etc.
    
    # So we need to sum all 4 lanes.
    
    # Let me do a horizontal add:
    # ymm0 = [a, b, c, d]
    # We want a+b+c+d
    
    # One approach:
    # xmm1 = low 128 of ymm0 = [a, b]
    # xmm2 = high 128 of ymm0 = [c, d]
    # xmm3 = xmm1 + xmm2 = [a+c, b+d]
    # xmm4 = shuffle xmm3 to get [b+d, a+c] or similar
    # sum = xmm3[0] + xmm3[1]
    
    vmovloapiq xmm1, ymm0      # xmm1 = [a, b] (low 128)
    # For high 128, we can use vextractf128 or a shuffle
    # Let's use: vextractf128 to get high 128
    vextractf128 xmm2, ymm0, 1  # xmm2 = [c, d] (high 1128)
    addpd xmm1, xmm2             # xmm1 = [a+c, b+d]
    
    # Now horizontal add of xmm1: (a+c) + (b+d)
    # Shuffle: get [b+d, a+c] from xmm1
    # Use shufps with 0x1 to get [xmm1[1], xmm1[0], ..., ...]
    # Actually, movshdup can help, or shufps.
    
    # Let's use: shuffle xmm1 to get [b+d, a+c, b+d, a+c]
    # shufps xmm3, xmm1, xmm1, 0x1 -> selects from high byte: lane 1, lane 0, lane 1, lane 0
    # For packed double, shufps still works on 128-bit with 4 single-precision elements.
    # This is getting complicated. Let me use a simpler approach.
    
    # Simpler: just do two scalar adds
    # Extract the two doubles from xmm1 and add them.
    
    # Actually, let me use: 
    # movshdup xmm2, xmm1  -> xmm2 = [xmm1[1], xmm1[1]] = [b+d, b+d]
    # Hmm, that gives [b+d, b+d]. Not what I want.
    
    # Let me just extract both and add:
    # xmm1 = [a+c, b+d]
    # Get first double: movq / vmovq
    # Get second double: 
    # 
    # Actually, the simplest: 
    # vextractpd xmm2, xmm1, 1   -> xmm2 = [b+d, b+d]
    # vmovq xmm3, xmm1           -> xmm3 = [a+c, 0] (low 64 bits)
    # No, this is getting messy.
    
    # Let me try a different approach for the whole thing. Maybe I should just do scalar for the tail and vector for the bulk, but handle the reduction differently.
    
    # Actually, let me reconsider. Let me just extract both doubles and add:
    # From xmm1 = [a+c, b+d]:
    #   double1 = a+c (at offset 0)
    #   double2 = b+d (at offset 8)
    # sum_vec = double1 + double2
    
    # I'll use vextractpd and vmovq or similar.
    
    # Let me use:
    # xmm2 = high double of xmm1
    vextractpd xmm2, xmm1, 1    # xmm2 = [b+d, b+d] (duplicates the high double)
    # Now xmm1 has [a+c, b+d] in low 64 bits... wait, xmm1 is 128-bit with two doubles.
    # I want to add the two doubles in xmm1.
    
    # Method: 
    # xmm3 = xmm1
    # shuffle xmm3 to get [b+d, a+c, b+d, a+c]
    # Then addpd xmm1, xmm3, take low double.
    
    # For 128-bit, shufps operates on 4 single-precision elements.
    # Let me use: 
    # pshufd xmm3, xmm1, 0x1  -> swaps the two 64-bit halves
    # This should work!
    
    movaps xmm3, xmm1
    pshufd xmm3, xmm3, 1      # xmm3 = [b+d, a+c, b+d, a+c]
    addpd xmm1, xmm3           # xmm1 = [a+c+b+d, b+d+a+c, ...]
    # Low double is the sum
    
    # Now ymm0_vec_sum is in the low double of xmm1
    # Let's call this sum_vec, stored in xmm1 (low double)
    
    # Now scalar part: for j from r11 to i
    # r11 is the number of elements processed by vector (multiple of 4)
    # We need to process j = r11, r11+1, ..., i
    # But rsi has been advanced? No, rsi still points to L[i][0]
    # Wait, I used r13 for the vector loop, so rsi is still at L[i][0]
    # But I need L[i][r11], which is at rsi + 8*r11
    
    # Let me set up the scalar loop
    # r9 is currently r11 (no, r9 was the loop variable, now r9 = r11)
    # Actually, r9 was used in the vector loop and ended up equal to r11 (since we exited when j >= r11)
    # Wait, no: we check cmp r9, r11; jge .vec_done. So when we exit, r9 >= r11.
    # But we add r9, 4 at the end, so r9 could be r11 or r11+4... 
    # Actually, since r11 is a multiple of 4, and we start at 0, step 4, we'll have r9 = r11 exactly when we exit.
    # Wait, the check is at the top: cmp r9, r11. If r9 >= r11, we exit.
    # So r9 starts at 0, 4, 8, ... and we exit when r9 >= r11.
    # Since r11 is a multiple of 4, the last iteration has r9 = r11 - 4, then we add 4 to get r9 = r11, and next iteration exits.
    # So r9 = r11 after the vector loop. Good.
    
    # Now scalar part: j from r11 to i
    # L[i][j] is at rsi + 8*j
    # x[j] is at rdx + 8*j
    
    # Let me use a pointer for L[i][r11] and x[r11]
    # r15 = rsi + 8*r11 (pointer to L[i][r11])
    # rdx is x, so x[r11] is at rdx + 8*r11
    
    # Let me use r13 as L pointer and r14 as x pointer for scalar part
    lea r13, [rsi + r11*8]    # r13 = L[i][r11]
    lea r14, [rdx + r11*8]    # r14 = x[r11]
    
    # Clear xmm2 for scalar accumulation... wait, I need to add to sum_vec
    # sum_vec is in xmm1 (low double)
    # Let me load it into a register for scalar accumulation
    
    # Let me use xmm2 as the scalar accumulator, initialized with sum_vec
    movsd xmm2, xmm1          # xmm2 = sum_vec (in low double, rest is whatever)
    
    # Scalar loop: for j from r11 to i
    # r9 = r11, we need to go to i
    # r8 = i
    
    .scalar_loop:
    cmp r9, r8
    jg .scalar_done
    
    # Load L[i][j]
    movsd xmm3, [r13]
    # Load x[j]
    vmulpd xmm3, xmm3, [r14]   # Wait, vmulpd multiplies both doubles, I only want the low one
    # Actually, movsd loads one double, so xmm3 has the value in low 64 bits.
    # But vmulpd will multiply both 64-bit halves. Let me use mulsd instead.
    # Actually, I used movsd, so the upper part is undefined. Let me use mulsd.
    mulsd xmm3, [r14]          # xmm3 = L[i][j] * x[j] (low double)
    # Add to accumulator
    addsd xmm2, xmm3
    
    # Advance
    lea r13, [r13 + 8]
    lea r14, [r14 + 8]
    add r9, 1
    
    jmp .scalar_loop
    
.scalar_done:
    # xmm2 now has the total sum for row i
    # Store to y[i] = rcx + 8*i
    movsd [rcx], xmm2
    
    # Advance pointers for next row
    lea rcx, [rcx + 8]         # y[i+1]
    lea rsi, [rsi + r12*8]    # L[i+1][0], advance by n doubles
    
    # Next row
    add r8, 1
    jmp .row_loop
    
.done_all_rows:
    vzeroupper
    ret

.size trmv, .-trmv
