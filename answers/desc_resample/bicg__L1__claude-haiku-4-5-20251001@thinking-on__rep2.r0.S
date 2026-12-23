.globl bicg
bicg:
    # Save callee-saved register
    push %r12
    
    # Parameters:
    # rdi = m (long)
    # rsi = n (long)
    # rdx = A (const double *)
    # rcx = s (double *)
    # r8 = q (double *)
    # r9 = p (const double *)
    # [rsp + 16] = r (const double *)
    
    # Initialize s to 0
    xorpd %xmm0, %xmm0  # xmm0 = 0.0
    xor %r10, %r10      # j = 0
    
.clear_s:
    cmp %rdi, %r10      # j < m?
    jge .row_loop_start
    movsd %xmm0, (%rcx, %r10, 8)  # s[j] = 0
    inc %r10
    jmp .clear_s
    
.row_loop_start:
    xor %r11, %r11      # i = 0
    mov 16(%rsp), %r12  # r12 = pointer to r
    
.row_loop:
    cmp %rsi, %r11      # i < n?
    jge .row_loop_end
    
    # Load r[i]
    movsd (%r12, %r11, 8), %xmm1  # xmm1 = r[i]
    
    # Initialize q[i]
    xorpd %xmm2, %xmm2  # xmm2 = 0.0
    
    # Loop over columns
    xor %r10, %r10      # j = 0
    
.col_loop:
    cmp %rdi, %r10      # j < m?
    jge .col_loop_end
    
    # Compute A[i*m + j]
    mov %r11, %rax
    imul %rdi, %rax     # rax = i * m
    add %r10, %rax      # rax = i*m + j
    
    movsd (%rdx, %rax, 8), %xmm3  # xmm3 = A[i*m + j]
    movsd (%r9, %r10, 8), %xmm4   # xmm4 = p[j]
    
    # q[i] += A[i*m + j] * p[j]
    movsd %xmm3, %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm2
    
    # s[j] += r[i] * A[i*m + j]
    movsd (%rcx, %r10, 8), %xmm5  # xmm5 = s[j]
    mulsd %xmm1, %xmm3  # xmm3 = r[i] * A[i*m + j]
    addsd %xmm3, %xmm5
    movsd %xmm5, (%rcx, %r10, 8)  # s[j] = s[j] + ...
    
    inc %r10
    jmp .col_loop
    
.col_loop_end:
    # Store q[i]
    movsd %xmm2, (%r8, %r11, 8)
    
    inc %r11
    jmp .row_loop
    
.row_loop_end:
    # Restore callee-saved register
    pop %r12
    ret
