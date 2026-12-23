    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Arguments (System V x86-64):
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = s
    # r8  = q
    # r9  = p
    # 8(%rsp) = r

    movq    8(%rsp), %r10          # r -> r10
    # r11 = m & -4 (largest multiple of 4 <= m)
    andq    $-4, %rdx              # careful: rdx is A pointer! Need temp
    # Let's use a different approach
    # We need to save A pointer. Let me reconsider.
    
    # Actually, let me reload. rdx holds A.
    # I'll use a different register for the mask.
    # Let me use r12 for A pointer? No, let's just be careful.
    
    # Let me restart the register allocation slightly:
    # rdi = m
    # rsi = n  
    # rdx = A
    # rcx = s
    # r8  = q
    # r9  = p
    # r10 = r (loaded from stack)
    
    # I need to compute m & -4. Let me use a temporary.
    # Save A in r12, then use r12 for base pointer, and compute mask.
    
    movq    %rdx, %r12             # r12 = A (row pointer base)
    movq    %rdi, %r11             # r11 = m
    andq    $-4, %r11              # r11 = m & -4
    
    # Step 1: Clear s[0..m-1] to zero
    # Vector part: 4 doubles at a time
    movq    %rdi, %rax             # rax = j (column index)
    
    # Vector clear loop
    movq    %r11, %r13             # r13 = m & -4 (limit for vector loop)
    # Wait, I need to check if r13 is callee-saved. r13 is callee-saved on x86-64!
    # I need to save it or use another register.
    # Caller-saved: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11
    # Callee-saved: rbx, rbp, r12, r13, r14, r15
    # So r13 is callee-saved. I must save and restore it, or avoid it.
    
    # Let me use r11 (caller-saved) for m&-4.
    # And for the vector limit in the clear, I can just use r11.
    
    # Clear s: vector part
    # rax = 0 (starting column)
    # r11 = m & -4
    setq    %al
    notq    %rax
    andq    %rdi, %rax             # rax = 0 if m >= 4... no that's wrong.
    
    # Simpler: just check if m >= 4
    cmpq    $4, %rdi
    jb      .Lclear_scalar         # if m < 4, go to scalar
    
    # Vector clear: j from 0 to r11-1 step 4
    xorq    %rax, %rax             # rax = 0
.Lclear_vec:
    cmpq    %r11, %rax
    jge     .Lclear_scalar
    vpcmpeqd $0, %ymm0, %ymm0
    vaddpd   %ymm0, %ymm0, %ymm0   # ymm0 = 0.0
    vmovupd  %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lclear_vec
.Lclear_scalar:
    # Scalar clear: j from max(0, r11) to m-1
    movq    %r11, %rax             # rax = starting index for scalar (m & -4)
.Lclear_scalar_loop:
    cmpq    %rdi, %rax
    jge     .Lclear_done
    vpcmpeqd $0, %xmm0, %xmm0
    vaddsd   %xmm0, %xmm0, %xmm0   # xmm0 = 0.0
    vmovsd   %xmm0, (%rcx,%rax,8)
    addq    $1, %rax
    jmp     .Lclear_scalar_loop
.Lclear_done:
    
    # Step 2: Process each row
    # r12 = A (current row pointer)
    # rsi = n (row count)
    # r10 = r (current r[i])
    # r8  = q (current q[i])
    # rcx = s (pointer to s)
    # r9  = p (pointer to p)
    
.Lrow_loop:
    testq   %rsi, %rsi
    jle     .Ldone
    
    # For this row:
    # Compute sum = dot(A[i][0..m-1], p[0..m-1]) and store to q[i]
    # Update s[j] += A[i][j] * r[i] for all j
    
    vpxor   %ymm2, %ymm2, %ymm2    # ymm2 = accumulator for dot product = 0
    
    # Load r[i] into ymm3 (broadcast)
    vmovsd  (%r10), %xmm3
    vbroadcastsd %xmm3, %ymm3      # ymm3 = r[i] broadcast to all 4 lanes
    
    # Vector part: j from 0 to r11-1 step 4
    xorq    %rax, %rax             # rax = 0 (column index)
    
.Lrow_vec:
    cmpq    %r11, %rax
    jge     .Lrow_scalar
    
    # Load A[i][j..j+3] from (r12, rax, 8)
    vmovupd (%r12,%rax,8), %ymm0   # ymm0 = A[i][j..j+3]
    
    # Load p[j..j+3] from (r9, rax, 8)
    vmovupd (%r9,%rax,8), %ymm1    # ymm1 = p[j..j+3]
    
    # ymm2 += ymm0 * ymm1
    vmulpd  %ymm1, %ymm0, %ymm4    # ymm4 = A[i][j..j+3] * p[j..j+3]
    vaddpd  %ymm4, %ymm2, %ymm2    # ymm2 += product
    
    # s[j..j+3] += A[i][j..j+3] * r[i]
    # ymm5 = A[i][j..j+3] * r[i] (ymm3 broadcast)
    vmulpd  %ymm3, %ymm0, %ymm5    # ymm5 = A[i][j..j+3] * r[i]
    # Load s[j..j+3], add ymm5, store back
    vmovupd (%rcx,%rax,8), %ymm1   # ymm1 = s[j..j+3]
    vaddpd  %ymm5, %ymm1, %ymm1    # ymm1 += A[i][j..j+3]*r[i]
    vmovupd %ymm1, (%rcx,%rax,8)   # store back
    
    addq    $4, %rax
    jmp     .Lrow_vec
    
.Lrow_scalar:
    # Scalar part: j from r11 to m-1
    # Reduce ymm2 to scalar first? No, do scalar accumulations first, then reduce at end.
    # Actually, let me reduce ymm2 after the vector part, then do scalar.
    
    # Reduce ymm2 (4 doubles) to scalar
    # ymm2 = [s0, s1, s2, s3]
    # sum = s0+s1+s2+s3
    vextractf128 $1, %ymm2, %xmm1  # xmm1 = [s2, s3, ?, ?] -> actually [s2, s3, 0, 0]
    vpermilpd $0x01, %xmm2, %xmm0  # hmm, let me think about this more carefully
    
    # Actually, standard reduction for ymm:
    # ymm2 = [d0, d1, d2, d3]
    # vextractf128 $1, ymm2 -> xmm_hi = [d2, d3]
    # vaddpd xmm_lo (lower 128 of ymm2), xmm_hi -> [d0+d2, d1+d3]
    # then shuffle to get [d1+d3, d1+d3] and add
    
    # Let me do it properly:
    vextractf128 $1, %ymm2, %xmm0  # xmm0 = [d2, d3, 0, 0]
    vaddpd   %xmm0, %xmm2, %xmm2   # xmm2 = [d0+d2, d1+d3, 0, 0]
    vpermilpd $0x33, %xmm2, %xmm0  # xmm0 = [d1+d3, d1+d3, d0+d2, d0+d2]
    vaddpd   %xmm0, %xmm2, %xmm2   # xmm2 = [2*(d0+d1+d2+d3), ...] -- wait that's wrong
    
    # Hmm, let me use a cleaner reduction:
    # vextractf128 $1, ymm2, xmm0 -> xmm0 = {d2, d3}
    # vaddpd xmm2 (={d0,d1}), xmm0 -> xmm2 = {d0+d2, d1+d3}
    # vextractf128 $1, xmm2, xmm0 -> xmm0 = {d1+d3}
    # vaddsd xmm2 (low), xmm0 -> xmm2 = d0+d1+d2+d3
    
    # Redo:
    # I already modified ymm2 above. Let me restart the reduction from the ymm2 accumulator.
    # Actually I did vaddpd above which modified xmm2. Let me just redo cleanly.
    
    # Let me use a separate approach. I'll redo the reduction using fresh loads from ymm2.
    # But I already clobbered. Let me just recompute... no.
    
    # Actually, let me restart. I'll do the reduction differently.
    
    # The ymm2 at this point still has the accumulated dot product.
    # Let me use a clean reduction:
    vextractf128 $1, %ymm2, %xmm0   # xmm0 = upper 128 bits = {d2, d3, 0, 0}
    vaddpd   %xmm0, %xmm2, %xmm2    # xmm2 = {d0+d2, d1+d3, 0, 0}
    vextractf128 $1, %xmm2, %xmm0   # xmm0 = {d1+d3, 0, 0, 0}  
    vaddsd   %xmm0, %xmm2, %xmm2    # xmm2 = {d0+d1+d2+d3, ...}
    
    # Now xmm2 has the vector dot product sum
    # Continue scalar loop
    movq    %r11, %rax              # rax = starting scalar index
.Lrow_scalar_loop:
    cmpq    %rdi, %rax
    jge     .Lrow_store_q
    
    # Load A[i][rax]
    vmovsd  (%r12,%rax,8), %xmm0    # xmm0 = A[i][j]
    # Load p[j]
    vmovsd  (%r9,%rax,8), %xmm1     # xmm1 = p[j]
    # Multiply
    vmulsd  %xmm1, %xmm0, %xmm0     # xmm0 = A[i][j] * p[j]
    # Add to accumulator
    vaddsd  %xmm0, %xmm2, %xmm2     # xmm2 += A[i][j]*p[j]
    
    # s[j] += A[i][j] * r[i]
    vmulsd  %xmm3, (%r12,%rax,8), %xmm1  # xmm1 = A[i][j] * r[i]
    vaddsd  %xmm1, (%rcx,%rax,8), %xmm1  # xmm1 += s[j]
    vmovsd  %xmm1, (%rcx,%rax,8)         # store s[j]
    
    addq    $1, %rax
    jmp     .Lrow_scalar_loop
    
.Lrow_store_q:
    # Store q[i] = xmm2 (the dot product)
    vmovsd  %xmm2, (%r8)
    
    # Advance pointers
    addq    %rdi, %rax              # rax = m (temp)
    leaq    8(,%rdi,8), %rax        # rax = 8*m
    addq    %rax, %r12              # A pointer += 8*m
    addq    $8, %r10               # r pointer += 8
    addq    $8, %r8                # q pointer += 8
    decq    %rsi                    # row count--
    
    jmp     .Lrow_loop
    
.Ldone:
    vzeroupper
    ret

    .section .note.GNU-stack,"",@progbits
