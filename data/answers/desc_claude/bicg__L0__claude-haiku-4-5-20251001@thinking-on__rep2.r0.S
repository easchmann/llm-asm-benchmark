.globl bicg
bicg:
    push rbp
    mov rbp, rsp
    push r12
    
    # Get r pointer from stack
    mov r10, [rbp + 16]
    
    # Initialize s[0..m-1] = 0.0
    xorpd xmm0, xmm0
    xor rax, rax
    
.init_s:
    cmp rax, rdi
    jge .init_done
    movsd [rcx + rax*8], xmm0
    inc rax
    jmp .init_s
    
.init_done:
    # Main loop over rows: i from 0 to n-1
    xor r11, r11
    
.row_loop:
    cmp r11, rsi
    jge .row_done
    
    # Initialize q[i] = 0.0
    movsd qword [r8 + r11*8], xmm0
    
    # Inner loop over columns: j from 0 to m-1
    xor rax, rax
    
.col_loop:
    cmp rax, rdi
    jge .col_done
    
    # Calculate A index: i*m + j
    mov r12, r11
    imul r12, rdi
    add r12, rax
    
    # Load A[i*m + j]
    movsd xmm1, [rdx + r12*8]
    
    # Load r[i]
    movsd xmm2, [r10 + r11*8]
    
    # Load p[j]
    movsd xmm3, [r9 + rax*8]
    
    # s[j] += r[i] * A[i*m + j]
    mulsd xmm2, xmm1
    movsd xmm4, [rcx + rax*8]
    addsd xmm4, xmm2
    movsd [rcx + rax*8], xmm4
    
    # q[i] += A[i*m + j] * p[j]
    movsd xmm5, [r8 + r11*8]
    mulsd xmm1, xmm3
    addsd xmm5, xmm1
    movsd [r8 + r11*8], xmm5
    
    inc rax
    jmp .col_loop
    
.col_done:
    inc r11
    jmp .row_loop
    
.row_done:
    pop r12
    pop rbp
    ret
