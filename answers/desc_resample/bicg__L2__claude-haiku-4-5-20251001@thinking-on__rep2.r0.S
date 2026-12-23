.globl bicg
bicg:
    push r12
    mov r10, [rsp + 16]  # r pointer
    
    # Compute s = A^T * r
    xor r11, r11  # j counter (columns)
    
loop_s:
    cmp r11, rdi
    jge done_s
    
    xorpd xmm0, xmm0  # accumulator for s[j]
    xor r12, r12  # i counter (rows)
    
loop_s_inner:
    cmp r12, rsi
    jge store_s
    
    # Compute index: i*m + j
    mov rax, r12
    imul rax, rdi
    add rax, r11
    
    # Load A[i*m + j] and r[i]
    movsd xmm1, [rdx + rax*8]
    movsd xmm2, [r10 + r12*8]
    
    # Multiply and accumulate
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r12
    jmp loop_s_inner
    
store_s:
    movsd [rcx + r11*8], xmm0
    inc r11
    jmp loop_s
    
done_s:
    # Compute q = A * p
    xor r11, r11  # i counter (rows)
    
loop_q:
    cmp r11, rsi
    jge done_q
    
    xorpd xmm0, xmm0  # accumulator for q[i]
    xor r12, r12  # j counter (columns)
    
loop_q_inner:
    cmp r12, rdi
    jge store_q
    
    # Compute index: i*m + j
    mov rax, r11
    imul rax, rdi
    add rax, r12
    
    # Load A[i*m + j] and p[j]
    movsd xmm1, [rdx + rax*8]
    movsd xmm2, [r9 + r12*8]
    
    # Multiply and accumulate
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r12
    jmp loop_q_inner
    
store_q:
    movsd [r8 + r11*8], xmm0
    inc r11
    jmp loop_q
    
done_q:
    pop r12
    ret
