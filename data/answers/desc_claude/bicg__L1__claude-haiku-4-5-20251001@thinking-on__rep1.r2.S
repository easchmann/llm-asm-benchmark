.globl bicg
bicg:
    push %r12
    
    # Arguments (System V AMD64 ABI):
    # %rdi = m (number of columns)
    # %rsi = n (number of rows)
    # %rdx = A (matrix, n x m, row-major)
    # %rcx = s (output, m elements)
    # %r8 = q (output, n elements)
    # %r9 = p (input, m elements)
    # 16(%rsp) = r (input, n elements) [after push r12]
    
    # Initialize s array to all zeros
    xorpd %xmm0, %xmm0
    xor %rax, %rax
    
.L_zero_s_loop:
    cmp %rdi, %rax
    jge .L_init_rows
    movsd %xmm0, (%rcx, %rax, 8)
    add $1, %rax
    jmp .L_zero_s_loop
    
.L_init_rows:
    mov 16(%rsp), %r10
    xor %r11, %r11
    
.L_row_loop:
    cmp %rsi, %r11
    jge .L_done
    
    # Initialize q[i] = 0
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r8, %r11, 8)
    
    # Load r[i]
    movsd (%r10, %r11, 8), %xmm3
    
    xor %r12, %r12
    
.L_col_loop:
    cmp %rdi, %r12
    jge .L_next_row
    
    # Calculate A offset: i*m + j
    mov %r11, %rax
    imul %rdi, %rax
    add %r12, %rax
    
    # Load A[i*m + j]
    movsd (%rdx, %rax, 8), %xmm1
    
    # Update q[i] += A[i*m + j] * p[j]
    movsd (%r9, %r12, 8), %xmm2
    movsd (%r8, %r11, 8), %xmm4
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm4
    movsd %xmm4, (%r8, %r11, 8)
    
    # Update s[j] += r[i] * A[i*m + j]
    movsd (%rcx, %r12, 8), %xmm2
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rcx, %r12, 8)
    
    add $1, %r12
    jmp .L_col_loop
    
.L_next_row:
    add $1, %r11
    jmp .L_row_loop
    
.L_done:
    pop %r12
    ret
