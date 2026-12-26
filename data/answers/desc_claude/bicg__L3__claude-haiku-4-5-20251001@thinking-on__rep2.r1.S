.globl bicg

bicg:
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    
    # Arguments (System V x86-64 calling convention):
    # rdi = m (number of columns)
    # rsi = n (number of rows)
    # rdx = A (pointer to matrix, row-major)
    # rcx = s (output vector, size m)
    # r8 = q (output vector, size n)
    # r9 = p (input vector, size m)
    # [rbp+16] = r (input vector, size n)
    
    # Load r pointer from stack
    mov 16(%rbp), %r10
    
    # Initialize loop counter for rows
    xor %r11, %r11  # i = 0
    
    # ===== Compute q = A * p =====
.q_loop_rows:
    cmp %rsi, %r11
    jge .s_start
    
    # Initialize accumulator for q[i]
    xorpd %xmm0, %xmm0
    
    # Precompute i*m for row offset
    mov %r11, %rax
    imul %rdi, %rax
    
    # Initialize column counter
    xor %r12, %r12  # j = 0
    
.q_loop_cols:
    cmp %rdi, %r12
    jge .q_row_done
    
    # Compute array index: i*m + j
    mov %rax, %r13
    add %r12, %r13
    
    # Load A[i*m + j]
    movsd (%rdx, %r13, 8), %xmm1
    
    # Load p[j]
    movsd (%r9, %r12, 8), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r12
    jmp .q_loop_cols
    
.q_row_done:
    # Store q[i] = accumulator
    movsd %xmm0, (%r8, %r11, 8)
    
    inc %r11
    jmp .q_loop_rows
    
    # ===== Compute s = A^T * r =====
.s_start:
    xor %r11, %r11  # j = 0
    
.s_loop_cols:
    cmp %rdi, %r11
    jge .s_end
    
    # Initialize accumulator for s[j]
    xorpd %xmm0, %xmm0
    
    # Initialize row counter
    xor %r12, %r12  # i = 0
    
.s_loop_rows:
    cmp %rsi, %r12
    jge .s_col_done
    
    # Compute array index: i*m + j
    mov %r12, %rax
    imul %rdi, %rax
    add %r11, %rax
    
    # Load A[i*m + j]
    movsd (%rdx, %rax, 8), %xmm1
    
    # Load r[i]
    movsd (%r10, %r12, 8), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r12
    jmp .s_loop_rows
    
.s_col_done:
    # Store s[j] = accumulator
    movsd %xmm0, (%rcx, %r11, 8)
    
    inc %r11
    jmp .s_loop_cols
    
.s_end:
    pop %r13
    pop %r12
    pop %rbp
    ret
