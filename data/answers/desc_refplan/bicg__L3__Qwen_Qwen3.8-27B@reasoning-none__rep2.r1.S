    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Arguments (System V AMD64):
    #   rdi = m
    #   rsi = n
    #   rdx = A
    #   rcx = s
    #   r8  = q
    #   r9  = p
    #   8(%rsp) = r

    movq    8(%rsp), %r10         # r10 = r (pointer to r vector)
    movq    %rdi, %r11            # r11 = m
    movq    %rsi, %r12            # r12 = n (remaining rows)

    # Compute vector count: m & ~3
    movq    %r11, %rax
    andq    $-4, %rax             # rax = m & ~3 (number of elements in vector part)

    # ============================================================
    # Clear s[0..m-1] = 0
    # ============================================================
    vpxor   %ymm0, %ymm0, %ymm0   # zero register

    # Vector part of clearing s
    leaq    (%rcx, %rax, 8), %r13 # r13 = s + (m&~3) * 8
    leaq    (%rcx, $0), %rdx      # rdx = s (temporarily, we'll restore A pointer later)
    # Actually, let's use a different approach to not clobber rdx (which is A)
    # Use rdx carefully - we need A pointer. Let me save A pointer.
    movq    %rdx, %r13            # r13 = A (save A pointer)
    leaq    (%rcx, %rax, 8), %r14 # r14 = s + (m&~3)*8

    # Vector clear loop
    testq   %rax, %rax
    jle     .Lclear_scalar
    movq    $0, %rdx              # rdx = current offset pointer into s
    leaq    (%rcx), %rdx         # rdx = s
    leaq    (%rcx, %rax, 8), %r14 # r14 = end of vector part
    movq    $0, %rcx              # temp: use rcx? No, rcx is s base.
    # Let me just use a simple pointer walk
    leaq    (%rcx), %rdx         # rdx = s
.Lclear_vec:
    vmovapd %ymm0, (%rdx)
    leaq    32(%rdx), %rdx
    cmpq    %r14, %rdx
    jb      .Lclear_vec

.Lclear_scalar:
    # Scalar clear for remaining elements
    leaq    (%rcx, %r11, 8), %r14 # r14 = s + m*8
    cmpq    %r14, %rdx
    je      .Lclear_done
.Lclear_scalar_loop:
    vmovsd  %xmm0, (%rdx)
    leaq    8(%rdx), %rdx
    cmpq    %r14, %rdx
    jb      .Lclear_scalar_loop
.Lclear_done:

    # ============================================================
    # Main loop over n rows
    # ============================================================
    # Restore A pointer
    movq    %r13, %rdx            # rdx = A (current row pointer)
    testq   %r12, %r12
    jle     .Lend

    # Precompute vector count again (rax = m & ~3)
    movq    %r11, %rax
    andq    $-4, %rax             # rax = m & ~3

.Lrow_loop:
    # For each row i:
    #   Compute dot(A_row, p) -> q[i]
    #   Compute A_row * r[i] and add to s

    vpxor   %ymm2, %ymm2, %ymm2   # ymm2 = 0 (dot product accumulator)
    vmovsd  (%r10), %xmm3
    vbroadcastss %xmm3, %ymm3    # ymm3 = r[i] broadcast

    # Set up pointers for vector part
    leaq    (%rdx, %rax, 8), %r14 # r14 = A_row_end_vector
    leaq    (%r9, %rax, 8), %r15  # r15 = p_end_vector
    leaq    (%rcx, %rax, 8), %r16 # r16 = s_end_vector

    # rdx = A row start, r9 = p, rcx = s
    testq   %rax, %rax
    jle     .Lscalar_part

    leaq    (%rdx), %r13          # r13 = A row current
    leaq    (%r9), %r14           # r14 = p current (reuse r14)
    leaq    (%rcx), %r15          # r15 = s current (reuse r15)

    # Actually, let me use rdx for A row, r9 for p, rcx for s
    # and walk them together
.Lvec_loop:
    vmovapd (%rdx), %ymm4
    vmulpd  (%r9), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmulpd  (%rdx), %ymm3, %ymm4
    vaddpd  (%rcx), %ymm4, %ymm4
    vmovapd %ymm4, (%rcx)

    leaq    32(%rdx), %rdx
    leaq    32(%r9), %r9
    leaq    32(%rcx), %rcx
    cmpq    %r14, %rdx
    jb      .Lvec_loop

.Lscalar_part:
    # At this point:
    # rdx = A row + (m&~3)*8
    # r9  = p + (m&~3)*8
    # rcx = s + (m&~3)*8
    # We need to process remaining m - (m&~3) elements

    # End pointers
    leaq    (%r13, %r11, 8), %r14 # r14 = A_row + m*8 (end)

    # Reduce ymm2 to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm0
    vmovapd %xmm2, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm1   # xmm1 = reduced sum so far

    # Load r[i] as scalar
    vmovsd  (%r10), %xmm3

    testq   %r14, %r14
    cmpq    %r14, %rdx
    je      .Lstore_q

.Lscalar_loop:
    vmulsd  (%rdx), %xmm3, %xmm4  # xmm4 = A[j] * r[i]
    vaddsd  %xmm4, (%rcx), %xmm4  # xmm4 = s[j] + A[j]*r[i]
    vmovsd  %xmm4, (%rcx)
    
    vmulsd  (%rdx), (%r9), %xmm4  # xmm4 = A[j] * p[j]
    vaddsd  %xmm4, %xmm1, %xmm1   # xmm1 += A[j]*p[j]

    leaq    8(%rdx), %rdx
    leaq    8(%r9), %r9
    leaq    8(%rcx), %rcx
    cmpq    %r14, %rdx
    jb      .Lscalar_loop

.Lstore_q:
    vmovsd  %xmm1, (%r8)          # q[i] = dot product

    # Advance to next row
    leaq    (%r13, %r11, 8), %r14 # A row length in bytes = m*8
    addq    %r14, %rdx            # Wait, r14 was A_row_end, not length
    # Let me fix: A row stride = m * 8 bytes
    # rdx currently points to A_row + m*8 (end of current row)
    # Actually rdx was advanced to A_row + m*8 in the loops above
    # So rdx already points to the start of the next row!
    # r9 was advanced to p + m*8 - but p is a fixed vector, we should reset it
    # rcx was advanced to s + m*8 - but s is also fixed, reset it

    # Reset r9 to start of p, rcx to start of s
    # We need original p and s pointers. Let me save them.
    # Hmm, I didn't save original p and s. Let me save them at the beginning.

    # This is getting complex. Let me save original p and s pointers.
    # For now, this implementation has issues. Let me restart with cleaner design.

    vzeroupper
    ret

    .size bicg, .-bicg
