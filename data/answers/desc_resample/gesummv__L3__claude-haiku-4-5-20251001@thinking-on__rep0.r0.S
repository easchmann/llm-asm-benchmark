.globl gesummv
gesummv:
    # Arguments:
    # rdi = n (long)
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # rsi = A (const double *)
    # rdx = B (const double *)
    # rcx = tmp (double *)
    # r8 = x (const double *)
    # r9 = y (double *)
    
    push r12
    
    test rdi, rdi
    jle .done
    
    xor r10, r10          # i = 0 (row counter)
    
.loop_i:
    cmp r10, rdi
    jge .done
    
    # Compute base index i*n
    mov rax, r10
    imul rax, rdi
    
    # Compute dot product of A[i,:] with x
    xorpd xmm2, xmm2     # sum_A = 0
    xor r11, r11         # j = 0 (column counter)
    
.loop_j_A:
    cmp r11, rdi
    jge .end_loop_j_A
    
    # Compute index i*n + j and load A[i*n + j]
    lea r12, [rax + r11]
    movsd xmm3, [rsi + r12*8]  # A[i*n + j]
    movsd xmm4, [r8 + r11*8]   # x[j]
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r11
    jmp .loop_j_A
    
.end_loop_j_A:
    # Multiply by alpha and store in tmp[i]
    movsd xmm3, xmm2
    mulsd xmm3, xmm0
    movsd [rcx + r10*8], xmm3
    
    # Compute dot product of B[i,:] with x
    xorpd xmm2, xmm2     # sum_B = 0
    xor r11, r11         # j = 0 (column counter)
    
.loop_j_B:
    cmp r11, rdi
    jge .end_loop_j_B
    
    # Compute index i*n + j and load B[i*n + j]
    lea r12, [rax + r11]
    movsd xmm3, [rdx + r12*8]  # B[i*n + j]
    movsd xmm4, [r8 + r11*8]   # x[j]
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r11
    jmp .loop_j_B
    
.end_loop_j_B:
    # Multiply by beta
    mulsd xmm2, xmm1
    
    # Load tmp[i], add beta*(B*x), and store in y[i]
    movsd xmm3, [rcx + r10*8]
    addsd xmm2, xmm3
    movsd [r9 + r10*8], xmm2
    
    inc r10
    jmp .loop_i
    
.done:
    pop r12
    ret
