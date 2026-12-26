.globl atax
.p2align 4
atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    
    # First compute tmp = A * x (m elements)
    # tmp[i] = sum over j of A[i*n + j] * x[j]
    
    xor r10, r10            # i = 0 (row counter for tmp computation)
    
.loop_tmp_row:
    cmp r10, rdi            # i < m?
    jge .end_tmp
    
    # Compute tmp[i] = A[i*n + j] dot x
    xorpd xmm0, xmm0       # sum = 0
    xor r11, r11            # j = 0
    
.loop_tmp_col:
    cmp r11, rsi            # j < n?
    jge .tmp_row_done
    
    # A[i*n + j] = A[i*n + j]
    mov rax, r10
    imul rax, rsi
    add rax, r11
    
    movsd xmm1, [rdx + rax*8]  # xmm1 = A[i*n + j]
    movsd xmm2, [rcx + r11*8]  # xmm2 = x[j]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r11
    jmp .loop_tmp_col
    
.tmp_row_done:
    movsd [r9 + r10*8], xmm0   # tmp[i] = sum
    
    inc r10
    jmp .loop_tmp_row
    
.end_tmp:
    # Now compute y = A^T * tmp (n elements)
    # y[j] = sum over i of A[i*n + j] * tmp[i]
    
    xor r10, r10            # j = 0 (column/output counter)
    
.loop_y_col:
    cmp r10, rsi            # j < n?
    jge .end_y
    
    # Compute y[j] = A^T[j] dot tmp
    xorpd xmm0, xmm0       # sum = 0
    xor r11, r11            # i = 0
    
.loop_y_row:
    cmp r11, rdi            # i < m?
    jge .y_col_done
    
    # A[i*n + j] = A[i*n + j]
    mov rax, r11
    imul rax, rsi
    add rax, r10
    
    movsd xmm1, [rdx + rax*8]  # xmm1 = A[i*n + j]
    movsd xmm2, [r9 + r11*8]   # xmm2 = tmp[i]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r11
    jmp .loop_y_row
    
.y_col_done:
    movsd [r8 + r10*8], xmm0   # y[j] = sum
    
    inc r10
    jmp .loop_y_col
    
.end_y:
    ret
