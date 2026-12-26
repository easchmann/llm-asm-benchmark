.globl bicg

bicg:
    push rbp
    mov rbp, rsp
    
    # Get r pointer from stack (7th argument)
    mov r10, [rbp + 16]
    
    # Initialize s to zeros
    xor r11, r11
    
.init_s:
    cmp r11, rdi
    jge .init_s_done
    xorpd xmm0, xmm0
    movsd [rcx + r11*8], xmm0
    inc r11
    jmp .init_s
    
.init_s_done:
    
    # Initialize q to zeros
    xor r11, r11
    
.init_q:
    cmp r11, rsi
    jge .init_q_done
    xorpd xmm0, xmm0
    movsd [r8 + r11*8], xmm0
    inc r11
    jmp .init_q
    
.init_q_done:
    
    # Main loop: for each row i
    xor r11, r11
    
.row_loop:
    cmp r11, rsi
    jge .done
    
    # Load r[i]
    movsd xmm0, [r10 + r11*8]
    
    # Compute q[i] and update s
    xorpd xmm1, xmm1
    
    xor r12, r12
    
.col_loop:
    cmp r12, rdi
    jge .col_loop_done
    
    # Compute index: i*m + j
    mov rax, r11
    imul rax, rdi
    add rax, r12
    
    # Load A[i*m + j]
    movsd xmm2, [rdx + rax*8]
    
    # q[i] += A[i*m + j] * p[j]
    movsd xmm3, [r9 + r12*8]
    mulsd xmm3, xmm2
    addsd xmm1, xmm3
    
    # s[j] += A[i*m + j] * r[i]
    mulsd xmm2, xmm0
    movsd xmm3, [rcx + r12*8]
    addsd xmm3, xmm2
    movsd [rcx + r12*8], xmm3
    
    inc r12
    jmp .col_loop
    
.col_loop_done:
    
    # Store q[i]
    movsd [r8 + r11*8], xmm1
    
    inc r11
    jmp .row_loop
    
.done:
    pop rbp
    ret
