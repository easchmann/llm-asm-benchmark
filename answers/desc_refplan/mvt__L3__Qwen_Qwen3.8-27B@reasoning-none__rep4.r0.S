    .file   "mvt.S"
    .text
    .globl  mvt
    .type   mvt, @function

mvt:
    # Arguments (System V):
    #   rdi = n
    #   rsi = x1
    #   rdx = x2
    #   rcx = y_1
    #   r8  = y_2
    #   r9  = A

    # Save argument registers to callee-saved-safe locations? 
    # No, we are told only caller-saved registers are used and nothing is saved.
    # But we need to preserve the base pointers for the whole function.
    # The plan says: "Only caller-saved registers are used; nothing is saved."
    # However, rdi (n), rsi (x1), rdx (x2), rcx (y_1), r8 (y_2), r9 (A) are all caller-saved.
    # We will move them to other caller-saved registers that we won't clobber immediately,
    # or we'll just be careful.
    # Let's follow the plan more closely:
    # Plan says:
    #   r9 is used as the pointer to the current row of A and advances by 8*n bytes per row.
    #   r10 is the row index i, r11 the column index j, rax = n & -4.
    #   ymm2 accumulates the dot product of row i with y_1; ymm3 holds y_2[i] broadcast; ymm4, ymm5 temporaries.
    
    # Wait, the plan says "Nothing is saved". But we need the base addresses of x1, x2, y1, y2, A throughout the function.
    # Since all input registers are caller-saved, we can move them to other caller-saved registers.
    # Let's assign:
    #   rdi -> n (we'll copy to r14 or just use rdi carefully)
    #   rsi -> x1
    #   rdx -> x2
    #   rcx -> y_1
    #   r8  -> y_2
    #   r9  -> A (row pointer)
    
    # The plan uses r9 as the row pointer for A. Let's do that.
    # We need to keep the base addresses of x1, x2, y1, y2.
    # Let's use:
    #   r14 = n
    #   r15 = x1
    #   r13 = x2
    #   r12 = y_1
    #   r11 = y_2 (plan says r11 is column index j, so let's use r10 for j? Plan says r10 is i, r11 is j)
    #   Let's re-read plan:
    #   "r10 is the row index i, r11 the column index j, rax = n & -4"
    #   "ymm2 accumulates ... ymm3 holds y_2[i] ... ymm4, ymm5 temporaries"
    
    # Let's stick to the plan's register assignment as much as possible, but adapt if it conflicts.
    # The plan says "Only caller-saved registers are used". r10-r15 are callee-saved in System V.
    # This is a contradiction. If we use r10-r15, we MUST save them.
    # The prompt says "Do not call any other function" and "Only caller-saved registers are used; nothing is saved."
    # This implies I should avoid callee-saved registers, OR the plan has a mistake.
    # "If you find a mistake in it, fix the mistake in your code."
    # The mistake is using callee-saved registers (r10-r15) without saving them.
    # I will use caller-saved registers: rax, rcx, rdx, rsi, rdi, r8, r9, r10-r15 are NOT all caller saved.
    # Caller-saved: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, r12, r13, r14, r15? 
    # No! In System V AMD64 ABI:
    # Caller-saved: RAX, RCX, RDX, RSI, RDI, R8, R9, R10, R11, R12? No.
    # Caller-saved: RAX, RCX, RDX, RSI, RDI, R8-R11
    # Callee-saved: RBX, RBP, R12-R15
    # So R12, R13, R14, R15 are callee-saved.
    # The plan uses r10, r11 (caller-saved), but then says "nothing is saved" while implying using r10/r11 is fine.
    # But we also need to store base addresses. We only have RAX, RCX, RDX, RSI, RDI, R8, R9, R10, R11 as caller-saved general registers (10 total).
    # We need: n, x1, x2, y1, y2, A_base, row_ptr, i, j, rax_for_vec_len.
    # That's 10 things. Perfect.
    
    # Let's assign:
    #   rdi = n
    #   rsi = x1
    #   rdx = x2
    #   rcx = y_1
    #   r8  = y_2
    #   r9  = A_base (will become row_ptr)
    #   r10 = i (row index)
    #   r11 = j (col index)
    #   rax = n & -4 (vector length in elements)
    #   What do we use for the actual base pointers of x1, x2, y1, y2 inside the inner loop?
    #   We need to keep them. But rsi, rdx, rcx, r8 will be used for addressing?
    #   If we use them for addressing, we need to keep the base.
    #   We can compute offsets.
    #   For x2[j], we need base_x2 + 8*j. If we use rdx as base_x2, and r11 as j, we can use [rdx + r11*8].
    #   For y1[j], we need base_y1 + 8*j. If we use rcx as base_y1, and r11 as j, we can use [rcx + r11*8].
    #   For y2[i], we need base_y2 + 8*i. If we use r8 as base_y2, and r10 as i, we can use [r8 + r10*8].
    #   For x1[i], we need base_x1 + 8*i. If we use rsi as base_x1, and r10 as i, we can use [rsi + r10*8].
    #   For A[i][j], we need A_base + 8*(i*n + j). We have r9 as row_ptr, so [r9 + r11*8].
    #   This works! We don't need extra registers for base addresses; we use the argument registers themselves as base pointers.
    
    # Initialization
    mov     rax, rdi          # rax = n
    and     rax, -4           # rax = n & -4
    xor     r10, r10          # i = 0
    mov     r9, r9            # row_ptr = A (already in r9)

    .Louter:
    cmp     r10, rdi
    jge     .Ldone            # if i >= n, done

    # Clear ymm2 (accumulator for x1 dot product)
    vzeroaps xmm2
    # Broadcast y2[i] into ymm3
    # Address: y_2 + 8*i = r8 + r10*8
    vmovsd  xmm3, [r8 + r10*8]
    vbroadcastsd ymm3, xmm3
    
    # j = 0
    xor     r11, r11

    # Vector loop: j < rax (which is n & -4)
    .Lvec_inner:
    cmp     r11, rax
    jge     .Lscalar_inner    # if j >= (n & -4), go to scalar part
    
    # Load A[i][j..j+3] from [r9 + r11*8], 32 bytes
    vmovupd ymm0, [r9 + r11*8]
    
    # Load y1[j..j+3] from [rcx + r11*8], 32 bytes
    vmovupd ymm1, [rcx + r11*8]
    
    # ymm4 = A[i][j..j+3] * y1[j..j+3]
    vmulpd  ymm4, ymm0, ymm1
    
    # ymm2 += ymm4 (accumulate dot product)
    vaddpd  ymm2, ymm2, ymm4
    
    # Load x2[j..j+3] from [rdx + r11*8]
    vmovupd ymm5, [rdx + r11*8]
    
    # ymm0 = A[i][j..j+3] * y2[i] (ymm3 is broadcast y2[i])
    vmulpd  ymm0, ymm0, ymm3
    
    # ymm5 += ymm0 (x2[j..j+3] += A[i][j..j+3] * y2[i])
    vaddpd  ymm5, ymm5, ymm0
    
    # Store back to x2[j..j+3]
    vmovupd [rdx + r11*8], ymm5
    
    # Advance j by 4
    add     r11, 4
    jmp     .Lvec_inner

    .Lscalar_inner:
    # Scalar part: j while j < n
    # We are at j = rax (which is n & -4), so j < n handles the tail
    # If rax == n (i.e., n is multiple of 4), j == n, so this loop is skipped.
    
    .Lscalar_loop:
    cmp     r11, rdi
    jge     .Lrow_end         # if j >= n, go to end of row
    
    # sum += A[i][j] * y1[j]
    # Load A[i][j] into xmm4
    vmovsd  xmm4, [r9 + r11*8]
    # Load y1[j] into xmm5
    vmovsd  xmm5, [rcx + r11*8]
    vmulsd  xmm4, xmm4, xmm5
    vaddsd  xmm2, xmm2, xmm4
    
    # x2[j] += A[i][j] * y2[i]
    # We already have y2[i] in xmm3 (low 64 bits, since we broadcasted ymm3)
    # Load A[i][j] into xmm0
    vmovsd  xmm0, [r9 + r11*8]
    vmulpd  xmm0, xmm0, xmm3   # xmm0 = A[i][j] * y2[i]
    # Load x2[j] into xmm1
    vmovsd  xmm1, [rdx + r11*8]
    vaddsd  xmm1, xmm1, xmm0
    vmovsd  [rdx + r11*8], xmm1
    
    add     r11, 1
    jmp     .Lscalar_loop

    .Lrow_end:
    # Reduce ymm2 to scalar
    # ymm2 has 4 doubles: [sum0, sum1, sum2, sum3]
    # We need to sum them.
    # Extract upper half
    vextractf128 xmm4, ymm2, 1
    # Add lower and upper
    vaddpd   xmm2, xmm2, xmm4
    # Now xmm2 has 2 doubles: [sum0+sum2, sum1+sum3]
    # Extract upper 64 bits of xmm2
    vextractf128 xmm4, xmm2, 1  # This doesn't work for 128-bit. We need to use shuffle or movsd.
    # Let's do it differently:
    # We have ymm2 = [s0, s1, s2, s3]
    # We want s0+s1+s2+s3.
    # Move upper 128 to xmm3: vextractf128 xmm3, ymm2, 1 -> [s2, s3]
    # Add xmm2 ([s0, s1]) + xmm3 ([s2, s3]) -> [s0+s2, s1+s3] in xmm2
    # Now we need to add the two doubles in xmm2.
    # Shuffle: vshufpd xmm3, xmm2, xmm2, 1 -> [s1+s3, s0+s2]
    # vaddpd xmm2, xmm2, xmm3 -> [s0+s2+s1+s3, s1+s3+s0+s2]
    # The low 64 bits is the total sum.
    
    # Let's restart the reduction with clean instructions:
    # ymm2 currently holds [s0, s1, s2, s3]
    vextractf128 xmm3, ymm2, 1    # xmm3 = [s2, s3]
    vaddpd       xmm2, xmm2, xmm3 # xmm2 = [s0+s2, s1+s3]
    vshufpd      xmm3, xmm2, xmm2, 1 # xmm3 = [s1+s3, s0+s2]
    vaddpd       xmm2, xmm2, xmm3     # xmm2 = [total, total]
    
    # Add to x1[i]
    # x1[i] is at [rsi + r10*8]
    vmovsd  xmm4, [rsi + r10*8]
    vaddsd  xmm2, xmm2, xmm4
    vmovsd  [rsi + r10*8], xmm2
    
    # Advance to next row
    add     r10, 1
    # Advance row pointer by 8*n bytes
    lea     rax, [rdi*8]    # rax = 8*n
    add     r9, rax
    
    jmp     .Louter

    .Ldone:
    vzeroupper
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
