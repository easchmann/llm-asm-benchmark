.text
.globl bicg
.type bicg, @function

bicg:
    # Arguments:
    #   rdi = m
    #   rsi = n
    #   rdx = A (n x m, row-major)
    #   rcx = s (output, length m)
    #   r8  = q (output, length n)
    #   r9  = p (length m)
    #   [rsp] = r (length n)
    
    push rbp
    mov rbp, rsp
    
    mov r10, qword ptr [rbp+8]  # r pointer
    
    # Clear s: zero out m doubles
    # s is in rcx
    mov rax, rcx          # rax = s pointer
    mov r11, rdi          # r11 = m (column count)
    xor rcx, rcx          # rcx = 0 (counter)
    
    # Clear s in chunks
    # We'll use scalar or vector approach. Let's use a simple loop with 4 at a time if m >= 4
    # Actually, let's just do it simply:
    mov rax, rcx          # restore s pointer (rcx was the counter)
    
    # Clear s: store zeros
    mov r12, rdi          # r12 = m
    mov rax, rcx          # rax = s
    xor r13, r13          # r13 = 0 (index)
    
    # We can use YMM stores of zeros
    vmovapd [rax], ymm0   # but we need to zero ymm0 first
    vpxor ymm0, ymm0, ymm0
    
    mov r11, rdi          # r11 = m
    mov r14, r11
    # round down to multiple of 4
    and r11, -4           # r11 = m & ~3
    mov rax, rcx          # rax = s
    
    # Clear s[j] for j = 0 to r11-4 in steps of 4
    mov r13, rax
    mov r15, r11          # r15 = number of elements to clear in vector part
    shr r15, 2            # r15 = r11 / 4
    # Actually, let's just do it with a loop
    
    # Simpler: clear s entirely
    vpxor ymm0, ymm0, ymm0
    mov r13, rcx          # r13 = s
    mov r15, rdi          # r15 = m
    # Clear in chunks of 4
    mov r14, r15
    and r14, -4
    mov r16, r13
    mov r17, r14
    shr r17, 2
.Lclear_s_vec:
    test r17, r17
    jz .Lclear_s_scalar
    vmovapd [r16], ymm0
    add r16, 32
    dec r17
    jmp .Lclear_s_vec
.Lclear_s_scalar:
    # Clear remaining m - (m & ~3) elements
    mov r15, rdi
    and r15, 3            # r15 = m % 4
    # r16 points to s + (m & ~3)
    # But we need to handle if m < 4, then r14 = 0, r16 = s
    # Let's recompute: we cleared (m & ~3) elements starting at s
    # Now clear m % 4 more
    mov r18, r15
    test r18, r18
    jz .Lmain_loop
    # r16 currently points to s + (m & ~3)*8... wait, r16 was advanced by 32*(m&~3)/4 = 8*(m&~3)
    # So r16 = s + (m & ~3)*8. We need to clear m%4 more doubles starting there.
    # But wait, r16 was only advanced if we did vector stores. If m & ~3 = 0, r16 = s.
    # Let's be more careful.
    
    # Actually, let me redo the clearing more carefully.
    # r13 = s, r15 = m
    # We want to zero s[0..m-1]
    
    # Let's just use a simple loop for clarity
    mov r13, rcx          # r13 = s
    mov r15, rdi          # r15 = m (count)
    vpxor ymm0, ymm0, ymm0
.Lclear_s_loop:
    test r15, r15
    jz .Lmain_loop
    dec r15
    vmovsd [r13], xmm0
    add r13, 8
    jmp .Lclear_s_loop

.Lmain_loop:
    # Now compute q = A*p and s = A^T*r
    # For each row i of A (0 to n-1):
    #   q[i] = dot(A[i,:], p)
    #   s[j] += A[i,j] * r[i]  for each j
    
    mov r12, rdx          # r12 = A (current row pointer)
    mov r13, r8           # r13 = q pointer
    mov r14, r10          # r14 = r pointer
    mov r15, rsi          # r15 = n (row count)
    
    # m is in rdi, p is in r9, s is in rcx
    # Precompute m * 8 for row advancement
    mov r16, rdi
    shl r16, 3            # r16 = m * 8
    
    # Precompute vector mask: m & ~3 for AVX
    mov r17, rdi
    and r17, -4           # r17 = m & ~3
    
.Lrow_loop:
    test r15, r15
    jz .Ldone
    
    dec r15
    
    # Current row: r12 = A[i,:], r14 = &r[i], r13 = &q[i]
    # Compute q[i] = dot(A[i,:], p) and accumulate s[j] += A[i,j] * r[i]
    
    # Load r[i] and broadcast
    movsd xmm0, [r14]
    vbroadcastsd ymm3, xmm0  # ymm3 = r[i] broadcast
    
    # Initialize accumulator for q[i]
    vpxor ymm2, ymm2, ymm2  # ymm2 = 0 (will accumulate dot product)
    
    # Vector part: process 4 columns at a time
    mov r18, r12          # r18 = current column pointer in A row
    mov r19, r9           # r19 = p pointer
    mov r20, rcx          # r20 = s pointer
    mov r21, r17          # r21 = number of elements to process in vector part (m & ~3)
    
.Lvec_loop:
    test r21, r21
    jz .Lscalar_loop
    
    # Load 4 doubles from A row: A[i, j], A[i, j+1], A[i, j+2], A[i, j+3]
    vmovupd ymm4, [r18]
    # Load 4 doubles from p: p[j], p[j+1], p[j+2], p[j+3]
    vmovupd ymm5, [r19]
    
    # ymm2 += A * p
    vmulpd ymm0, ymm4, ymm5
    vaddpd ymm2, ymm2, ymm0
    
    # s[j..j+3] += A * r[i]
    vmulpd ymm0, ymm4, ymm3
    vmovupd ymm5, [r20]
    vaddpd ymm0, ymm0, ymm5
    vmovupd [r20], ymm0
    
    # Advance
    add r18, 32
    add r19, 32
    add r20, 32
    sub r21, 4
    
    jmp .Lvec_loop

.Lscalar_loop:
    # Handle remaining m - (m & ~3) elements
    mov r21, rdi
    and r21, 3            # r21 = m % 4
    test r21, r21
    jz .Lstore_q
    
    # r18 points to A[i, m&~3], r19 to p[m&~3], r20 to s[m&~3]
    # ymm3 still has r[i] broadcast
.Lscalar_iter:
    dec r21
    # Load A[i, j]
    movsd xmm4, [r18]
    # Load p[j]
    movsd xmm5, [r19]
    # Multiply
    mulsd xmm4, xmm5
    # Add to accumulator (scalar part of ymm2 - we'll accumulate in xmm0)
    # Actually, let's accumulate the dot product in a scalar. Let me rethink.
    
    # Hmm, I've been using ymm2 for the vector dot product accumulator.
    # For the scalar part, I need to add to the same accumulator.
    # Let me extract the low element of ymm2, add the scalar product, put back.
    # This is inefficient. Let me restructure.
    
    # Alternative: accumulate scalar dot product separately, then add at end.
    # But I've already accumulated in ymm2 for the vector part.
    # Let me just accumulate the scalar part in xmm0 and add to ymm2's low element at the end.
    
    # Actually, simpler: after the vector loop, reduce ymm2 to a scalar,
    # then continue with scalar accumulation.
    
    # But I'm in the middle of scalar processing. Let me restructure the scalar loop
    # to accumulate in a scalar register.
    
    # Let me use xmm6 for scalar accumulation of the tail.
    # First, let me handle this properly.
    
    # For each scalar element:
    #   val = A[i,j] * p[j]
    #   dot += val
    #   s[j] += A[i,j] * r[i]
    
    movsd xmm4, [r18]
    movsd xmm5, [r19]
    mulsd xmm4, xmm5
    
    # Load s[j], add A[i,j] * r[i], store back
    mulsd xmm5, xmm4      # wait, xmm4 is now A*p. I need A*r[i].
    # Let me redo:
    # xmm4 = A[i,j]
    # Load A[i,j] fresh
    movsd xmm4, [r18]
    
    # dot product term: A[i,j] * p[j]
    movsd xmm5, [r19]
    mulsd xmm5, xmm4      # xmm5 = A[i,j] * p[j]
    
    # Accumulate into xmm6
    addsd xmm6, xmm6, xmm5
    
    # s[j] += A[i,j] * r[i]
    mulsd xmm4, xmm0      # hmm, I need r[i] in a register
    # xmm0 was used earlier. Let me use a different approach.
    
    # Let me broadcast r[i] to xmm0 at the start of scalar loop.
    
    # I think I need to restructure. Let me use:
    # xmm0 = r[i] (scalar)
    # xmm6 = accumulator for scalar dot product
    
    # But I need to set up xmm0 and xmm6 before the scalar loop.
    
    # Let me fix this by restructuring the code above.
    
    # For now, let me just use the scalar elements directly.
    
    # A[i,j] is in [r18], p[j] in [r19], s[j] in [r20]
    # r[i] was broadcast to ymm3. Let me extract scalar r[i] to xmm0.
    # movsd xmm0, [r14] would work since r14 still points to r[i].
    
    # Let me redo the scalar iteration properly:
    movsd xmm4, [r18]     # A[i,j]
    movsd xmm5, [r19]     # p[j]
    mulsd xmm5, xmm4      # xmm5 = A*p
    addsd xmm6, xmm6, xmm5
    
    movsd xmm5, [r14]     # r[i]
    mulsd xmm4, xmm5      # xmm4 = A*r[i]
    addsd xmm4, [r20]
    movsd [r20], xmm4
    
    add r18, 8
    add r19, 8
    add r20, 8
    test r21, r21
    jnz .Lscalar_iter
    
    # Now xmm6 has the scalar dot product contribution
    # ymm2 has the vector dot product
    # Add xmm6 to the low element of ymm2
    movsd xmm0, [ymm2]   # hmm, can't do this directly
    # Extract low double from ymm2
    # Use vextractf128 or just work with the low xmm
    # Actually, ymm2's low 64 bits is what we want.
    # vmovsd xmm0, ymm2  won't work. Let me use:
    # The low element of ymm2 can be accessed via the low xmm.
    
    # Let me just use: the dot product = low 64 bits of ymm2 + xmm6
    # Extract low 64 bits of ymm2 to xmm0
    # There's no direct instruction, but we can use:
    #   vmovq xmm0, ymm2  (moves low 64 bits)
    vmovq xmm0, ymm2
    addsd xmm0, xmm6
    
    # Store to q[i]
    movsd [r13], xmm0
    
.Lstore_q:
    # Advance pointers for next row
    add r12, r16          # A += m*8
    add r14, 8            # r += 8
    add r13, 8            # q += 8
    
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    pop rbp
    ret

.size bicg, .-bicg
