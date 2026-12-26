.globl bicg
bicg:
    pushq %r12
    
    # Arguments:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    # [rsp+16] = r (7th argument, after pushing r12)
    
    # Initialize s to all zeros
    xorpd %xmm0, %xmm0      # xmm0 = 0.0
    xorq %r10, %r10         # r10 = 0 (j counter)
    
.clear_s_loop:
    cmpq %rdi, %r10
    jge .done_clear_s
    movsd %xmm0, (%rcx,%r10,8)
    incq %r10
    jmp .clear_s_loop
    
.done_clear_s:
    # Load address of r array
    movq 16(%rsp), %r12
    
    # Main loop: for each row i
    xorq %r10, %r10         # r10 = 0 (i counter)
    
.row_loop:
    cmpq %rsi, %r10
    jge .done_rows
    
    # Compute q[i] = sum of A[i*m + j] * p[j]
    xorpd %xmm0, %xmm0     # xmm0 = accumulator for q[i]
    xorq %r11, %r11        # r11 = 0 (j counter)
    
.q_inner_loop:
    cmpq %rdi, %r11
    jge .done_q_inner
    
    # Calculate index: i*m + j
    movq %r10, %rax
    imulq %rdi, %rax
    addq %r11, %rax
    
    # xmm0 += A[i*m + j] * p[j]
    movsd (%rdx,%rax,8), %xmm1
    movsd (%r9,%r11,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r11
    jmp .q_inner_loop
    
.done_q_inner:
    movsd %xmm0, (%r8,%r10,8)
    
    # Update s[j] for all j: s[j] += r[i] * A[i*m + j]
    movsd (%r12,%r10,8), %xmm3     # xmm3 = r[i]
    xorq %r11, %r11                # r11 = 0 (j counter)
    
.s_inner_loop:
    cmpq %rdi, %r11
    jge .done_s_inner
    
    # Calculate index: i*m + j
    movq %r10, %rax
    imulq %rdi, %rax
    addq %r11, %rax
    
    # s[j] += r[i] * A[i*m + j]
    movsd (%rdx,%rax,8), %xmm0     # xmm0 = A[i*m + j]
    movsd (%rcx,%r11,8), %xmm2     # xmm2 = s[j]
    mulsd %xmm3, %xmm0             # xmm0 = r[i] * A[i*m + j]
    addsd %xmm0, %xmm2             # xmm2 = s[j] + r[i] * A[i*m + j]
    movsd %xmm2, (%rcx,%r11,8)
    
    incq %r11
    jmp .s_inner_loop
    
.done_s_inner:
    incq %r10
    jmp .row_loop
    
.done_rows:
    popq %r12
    ret
