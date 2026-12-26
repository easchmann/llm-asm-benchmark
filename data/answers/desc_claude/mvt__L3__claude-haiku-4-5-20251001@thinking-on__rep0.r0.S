.globl mvt
mvt:
    # Arguments:
    # rdi = n
    # rsi = x1 (double *)
    # rdx = x2 (double *)
    # rcx = y_1 (const double *)
    # r8 = y_2 (const double *)
    # r9 = A (const double *)
    
    push rbp
    mov rbp, rsp
    
    # First loop: x1 += A * y_1
    xor r10, r10        # i = 0
    
.L_loop1_i:
    cmp r10, rdi
    jge .L_loop1_done
    
    movsd xmm0, [rsi + r10*8]   # xmm0 = x1[i]
    xorpd xmm1, xmm1            # xmm1 = 0 (accumulator)
    xor r11, r11                 # j = 0
    
    # Calculate pointer to A[i*n]
    mov rax, r10
    imul rax, rdi
    lea rax, [r9 + rax*8]
    
.L_loop1_j:
    cmp r11, rdi
    jge .L_loop1_j_done
    
    # Load and compute A[i*n + j] * y_1[j]
    movsd xmm2, [rax + r11*8]   # xmm2 = A[i*n + j]
    movsd xmm3, [rcx + r11*8]   # xmm3 = y_1[j]
    mulsd xmm2, xmm3
    addsd xmm1, xmm2
    
    inc r11
    jmp .L_loop1_j
    
.L_loop1_j_done:
    addsd xmm0, xmm1
    movsd [rsi + r10*8], xmm0
    
    inc r10
    jmp .L_loop1_i
    
.L_loop1_done:
    
    # Second loop: x2 += A^T * y_2
    xor r10, r10        # i = 0
    
.L_loop2_i:
    cmp r10, rdi
    jge .L_loop2_done
    
    movsd xmm0, [rdx + r10*8]    # xmm0 = x2[i]
    xorpd xmm1, xmm1             # xmm1 = 0 (accumulator)
    xor r11, r11                  # j = 0
    
.L_loop2_j:
    cmp r11, rdi
    jge .L_loop2_j_done
    
    # A^T[i, j] = A[j, i] = A[j*n + i]
    mov rax, r11
    imul rax, rdi
    add rax, r10
    
    movsd xmm2, [r9 + rax*8]     # xmm2 = A[j*n + i]
    movsd xmm3, [r8 + r11*8]     # xmm3 = y_2[j]
    mulsd xmm2, xmm3
    addsd xmm1, xmm2
    
    inc r11
    jmp .L_loop2_j
    
.L_loop2_j_done:
    addsd xmm0, xmm1
    movsd [rdx + r10*8], xmm0
    
    inc r10
    jmp .L_loop2_i
    
.L_loop2_done:
    
    pop rbp
    ret
