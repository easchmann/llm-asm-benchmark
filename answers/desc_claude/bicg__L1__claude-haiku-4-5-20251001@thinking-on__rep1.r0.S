.globl bicg
bicg:
    push r12
    
    # Arguments:
    # rdi = m (number of columns)
    # rsi = n (number of rows)
    # rdx = A (matrix, n x m, row-major)
    # rcx = s (output, m elements)
    # r8 = q (output, n elements)
    # r9 = p (input, m elements)
    # rsp+16 = r (input, n elements) [after push r12]
    
    # Initialize s array to all zeros
    xorpd xmm0, xmm0
    xor rax, rax
    
.L_zero_s_loop:
    cmp rax, rdi
    jge .L_init_rows
    movsd [rcx + rax*8], xmm0
    add rax, 1
    jmp .L_zero_s_loop
    
.L_init_rows:
    mov r10, [rsp + 16]
    xor r11, r11
    
.L_row_loop:
    cmp r11, rsi
    jge .L_done
    
    # Initialize q[i] = 0
    xorpd xmm0, xmm0
    movsd [r8 + r11*8], xmm0
    
    # Load r[i]
    movsd xmm3, [r10 + r11*8]
    
    xor r12, r12
    
.L_col_loop:
    cmp r12, rdi
    jge .L_next_row
    
    # Calculate A offset: i*m + j
    mov rax, r11
    imul rax, rdi
    add rax, r12
    
    # Load A[i*m + j]
    movsd xmm1, [rdx + rax*8]
    
    # Update q[i] += A[i*m + j] * p[j]
    movsd xmm2, [r9 + r12*8]
    movsd xmm4, [r8 + r11*8]
    mulsd xmm2, xmm1
    addsd xmm4, xmm2
    movsd [r8 + r11*8], xmm4
    
    # Update s[j] += r[i] * A[i*m + j]
    movsd xmm2, [rcx + r12*8]
    mulsd xmm1, xmm3
    addsd xmm2, xmm1
    movsd [rcx + r12*8], xmm2
    
    add r12, 1
    jmp .L_col_loop
    
.L_next_row:
    add r11, 1
    jmp .L_row_loop
    
.L_done:
    pop r12
    ret
