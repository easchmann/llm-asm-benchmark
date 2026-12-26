.globl bicg
bicg:
    # Arguments (System V AMD64 calling convention):
    # %rdi: m (number of columns in A)
    # %rsi: n (number of rows in A)
    # %rdx: A (n x m matrix, row-major)
    # %rcx: s (output, m elements)
    # %r8:  q (output, n elements)
    # %r9:  p (input, m elements)
    # [rsp+8]: r (input, n elements, before stack adjustments)
    
    pushq %r12
    # After push: r is now at [rsp+16]
    movq 16(%rsp), %r10        # %r10 = pointer to r
    
    # ========================================
    # Compute q = A * p
    # For each row i: q[i] = sum(A[i*m + j] * p[j] for j in 0..m-1)
    # ========================================
    xorq %r11, %r11            # %r11 = i (row counter, 0 to n-1)
.L_q_row_loop:
    cmpq %rsi, %r11
    jge .L_q_row_done
    
    xorpd %xmm0, %xmm0         # %xmm0 = accumulator for q[i]
    xorq %r12, %r12            # %r12 = j (column counter, 0 to m-1)
    
.L_q_col_loop:
    cmpq %rdi, %r12
    jge .L_q_col_done
    
    # Compute index: i*m + j
    movq %r11, %rax
    imulq %rdi, %rax           # %rax = i*m
    addq %r12, %rax            # %rax = i*m + j
    
    # Load A[i*m + j]
    movsd (%rdx,%rax,8), %xmm1
    
    # Load p[j]
    movsd (%r9,%r12,8), %xmm2
    
    # Accumulate: q[i] += A[i*m + j] * p[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r12
    jmp .L_q_col_loop
    
.L_q_col_done:
    # Store q[i]
    movsd %xmm0, (%r8,%r11,8)
    
    incq %r11
    jmp .L_q_row_loop
    
.L_q_row_done:
    
    # ========================================
    # Compute s = A^T * r
    # For each column i: s[i] = sum(A[j*m + i] * r[j] for j in 0..n-1)
    # ========================================
    xorq %r11, %r11            # %r11 = i (column counter, 0 to m-1)
.L_s_col_loop:
    cmpq %rdi, %r11
    jge .L_s_col_done
    
    xorpd %xmm0, %xmm0         # %xmm0 = accumulator for s[i]
    xorq %r12, %r12            # %r12 = j (row counter, 0 to n-1)
    
.L_s_row_loop:
    cmpq %rsi, %r12
    jge .L_s_row_done
    
    # Compute index: j*m + i
    movq %r12, %rax
    imulq %rdi, %rax           # %rax = j*m
    addq %r11, %rax            # %rax = j*m + i
    
    # Load A[j*m + i]
    movsd (%rdx,%rax,8), %xmm1
    
    # Load r[j]
    movsd (%r10,%r12,8), %xmm2
    
    # Accumulate: s[i] += A[j*m + i] * r[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r12
    jmp .L_s_row_loop
    
.L_s_row_done:
    # Store s[i]
    movsd %xmm0, (%rcx,%r11,8)
    
    incq %r11
    jmp .L_s_col_loop
    
.L_s_col_done:
    popq %r12
    ret
