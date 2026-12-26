.globl bicg
bicg:
    push r12
    mov r10, [rsp + 16]
    
    # Initialize s to zeros
    xor r11, r11
init_s:
    cmp r11, rdi
    jge init_s_done
    movq $0, (rcx, r11, 8)
    inc r11
    jmp init_s
init_s_done:
    
    # Compute s = A^T * r
    # For each row i: s[j] += A[i*m + j] * r[i]
    xor r12, r12
loop_s_i:
    cmp r12, rsi
    jge loop_s_i_done
    movsd (r10, r12, 8), xmm7
    xor r11, r11
loop_s_j:
    cmp r11, rdi
    jge loop_s_j_done
    mov rax, r12
    imul rax, rdi
    add rax, r11
    movsd (rdx, rax, 8), xmm0
    mulsd xmm0, xmm7
    movsd (rcx, r11, 8), xmm1
    addsd xmm1, xmm0
    movsd xmm1, (rcx, r11, 8)
    inc r11
    jmp loop_s_j
loop_s_j_done:
    inc r12
    jmp loop_s_i
loop_s_i_done:
    
    # Compute q = A * p
    # For each row i: q[i] = sum_j (A[i*m + j] * p[j])
    xor r12, r12
loop_q_i:
    cmp r12, rsi
    jge loop_q_i_done
    xorpd xmm7, xmm7
    xor r11, r11
loop_q_j:
    cmp r11, rdi
    jge loop_q_j_done
    mov rax, r12
    imul rax, rdi
    add rax, r11
    movsd (rdx, rax, 8), xmm0
    movsd (r9, r11, 8), xmm1
    mulsd xmm0, xmm1
    addsd xmm7, xmm0
    inc r11
    jmp loop_q_j
loop_q_j_done:
    movsd xmm7, (r8, r12, 8)
    inc r12
    jmp loop_q_i
loop_q_i_done:
    
    pop r12
    ret
