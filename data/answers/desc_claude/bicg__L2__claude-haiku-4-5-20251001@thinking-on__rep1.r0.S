.globl bicg
bicg:
    # Arguments:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    # [rsp+8] = r (7th parameter, on stack after return address)
    
    mov r10, [rsp + 8]  # r10 = r pointer
    pxor xmm0, xmm0    # xmm0 = 0.0
    
    # Compute q = A * p
    # q[i] = sum_j A[i*m + j] * p[j] for i = 0..n-1
    xor r11, r11       # r11 = i (row index)
    
q_row_loop:
    cmp r11, rsi
    jge q_done
    
    movsd xmm1, xmm0   # accumulator for q[i]
    xor r12, r12       # r12 = j (column index)
    
q_col_loop:
    cmp r12, rdi
    jge q_col_end
    
    # Calculate index: i*m + j
    mov rax, r11
    imul rax, rdi
    add rax, r12
    
    # Load A[i*m + j] and p[j], multiply and accumulate
    movsd xmm2, [rdx + rax*8]  # A[i*m + j]
    movsd xmm3, [r9 + r12*8]   # p[j]
    mulsd xmm2, xmm3
    addsd xmm1, xmm2
    
    inc r12
    jmp q_col_loop
    
q_col_end:
    movsd [r8 + r11*8], xmm1   # q[i] = xmm1
    inc r11
    jmp q_row_loop
    
q_done:
    # Compute s = A^T * r
    # s[j] = sum_i A[i*m + j] * r[i] for j = 0..m-1
    xor r11, r11       # r11 = j (column index)
    
s_col_loop:
    cmp r11, rdi
    jge s_done
    
    movsd xmm1, xmm0   # accumulator for s[j]
    xor r12, r12       # r12 = i (row index)
    
s_row_loop:
    cmp r12, rsi
    jge s_row_end
    
    # Calculate index: i*m + j
    mov rax, r12
    imul rax, rdi
    add rax, r11
    
    # Load A[i*m + j] and r[i], multiply and accumulate
    movsd xmm2, [rdx + rax*8]  # A[i*m + j]
    movsd xmm3, [r10 + r12*8]  # r[i]
    mulsd xmm2, xmm3
    addsd xmm1, xmm2
    
    inc r12
    jmp s_row_loop
    
s_row_end:
    movsd [rcx + r11*8], xmm1   # s[j] = xmm1
    inc r11
    jmp s_col_loop
    
s_done:
    ret
