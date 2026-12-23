.globl mm2
mm2:
    # Save callee-saved registers
    push r12
    push r13
    push r14
    push r15
    
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # [rsp+40] = B, [rsp+48] = C, [rsp+56] = D
    
    mov r10, [rsp + 40]  # B
    mov r11, [rsp + 48]  # C
    mov r12, [rsp + 56]  # D
    
    # First loop: compute tmp = alpha * A * B
    xor r13, r13         # i = 0
.L_loop_i_tmp:
    cmp r13, rdi
    jge .L_done_tmp
    
    xor r14, r14         # j = 0
.L_loop_j_tmp:
    cmp r14, rsi
    jge .L_next_i_tmp
    
    xorpd xmm2, xmm2     # tmp[i*nj + j] = 0
    
    xor r15, r15         # k = 0
.L_loop_k_tmp:
    cmp r15, rdx
    jge .L_save_tmp
    
    # Compute index i*nk + k for A
    mov rax, r13
    imul rax, rdx
    add rax, r15
    
    # Load A[i*nk + k]
    movsd xmm3, [r9 + rax*8]
    
    # Compute index k*nj + j for B
    mov rax, r15
    imul rax, rsi
    add rax, r14
    
    # Load B[k*nj + j]
    movsd xmm4, [r10 + rax*8]
    
    # Compute alpha * A[i*nk + k] * B[k*nj + j]
    movsd xmm5, xmm0
    mulsd xmm5, xmm3
    mulsd xmm5, xmm4
    
    addsd xmm2, xmm5
    
    inc r15
    jmp .L_loop_k_tmp
    
.L_save_tmp:
    # Save tmp[i*nj + j]
    mov rax, r13
    imul rax, rsi
    add rax, r14
    movsd [r8 + rax*8], xmm2
    
    inc r14
    jmp .L_loop_j_tmp
    
.L_next_i_tmp:
    inc r13
    jmp .L_loop_i_tmp
    
.L_done_tmp:
    # Second loop: compute D = beta * D + tmp * C
    xor r13, r13         # i = 0
.L_loop_i_d:
    cmp r13, rdi
    jge .L_done
    
    xor r14, r14         # j = 0
.L_loop_j_d:
    cmp r14, rcx
    jge .L_next_i_d
    
    # Load D[i*nl + j] and multiply by beta
    mov rax, r13
    imul rax, rcx
    add rax, r14
    movsd xmm2, [r12 + rax*8]
    mulsd xmm2, xmm1
    
    xor r15, r15         # k = 0
.L_loop_k_d:
    cmp r15, rsi
    jge .L_save_d
    
    # Load tmp[i*nj + k]
    mov rax, r13
    imul rax, rsi
    add rax, r15
    movsd xmm3, [r8 + rax*8]
    
    # Load C[k*nl + j]
    mov rax, r15
    imul rax, rcx
    add rax, r14
    movsd xmm4, [r11 + rax*8]
    
    # Compute tmp[i*nj + k] * C[k*nl + j]
    mulsd xmm3, xmm4
    
    addsd xmm2, xmm3
    
    inc r15
    jmp .L_loop_k_d
    
.L_save_d:
    # Save D[i*nl + j]
    mov rax, r13
    imul rax, rcx
    add rax, r14
    movsd [r12 + rax*8], xmm2
    
    inc r14
    jmp .L_loop_j_d
    
.L_next_i_d:
    inc r13
    jmp .L_loop_i_d
    
.L_done:
    # Restore callee-saved registers
    pop r15
    pop r14
    pop r13
    pop r12
    ret
