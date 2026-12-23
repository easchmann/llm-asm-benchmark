.globl mm2
mm2:
    # Save callee-saved registers
    push r12
    push r13
    push r14
    push r15
    
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # [rsp+40] = B, [rsp+48] = C, [rsp+56] = D
    
    mov rax, [rsp+40]   # rax = B
    mov r10, [rsp+48]   # r10 = C
    mov r11, [rsp+56]   # r11 = D
    
    # Part 1: tmp[i][j] = alpha * sum_k(A[i][k] * B[k][j])
    xor r12, r12        # i = 0
.L_i_tmp:
    cmp r12, rdi
    jge .L_done_tmp
    
    xor r13, r13        # j = 0
.L_j_tmp:
    cmp r13, rsi
    jge .L_next_i_tmp
    
    xorpd xmm2, xmm2    # sum = 0
    xor r14, r14        # k = 0
.L_k_tmp:
    cmp r14, rdx
    jge .L_store_tmp
    
    # Load A[i][k] = A[i*nk + k]
    mov r15, r12
    imul r15, rdx
    add r15, r14
    movsd xmm3, [r9 + r15*8]
    
    # Load B[k][j] = B[k*nj + j]
    mov r15, r14
    imul r15, rsi
    add r15, r13
    movsd xmm4, [rax + r15*8]
    
    # Accumulate: sum += A[i][k] * B[k][j]
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r14
    jmp .L_k_tmp
    
.L_store_tmp:
    # Multiply by alpha and store in tmp[i][j]
    mulsd xmm2, xmm0
    mov r15, r12
    imul r15, rsi
    add r15, r13
    movsd [r8 + r15*8], xmm2
    
    inc r13
    jmp .L_j_tmp
    
.L_next_i_tmp:
    inc r12
    jmp .L_i_tmp
    
.L_done_tmp:
    
    # Part 2: D[i][j] = beta * D[i][j] + sum_k(tmp[i][k] * C[k][j])
    xor r12, r12        # i = 0
.L_i_d:
    cmp r12, rdi
    jge .L_done_d
    
    xor r13, r13        # j = 0
.L_j_d:
    cmp r13, rcx
    jge .L_next_i_d
    
    # Load D[i][j] and multiply by beta
    mov r15, r12
    imul r15, rcx
    add r15, r13
    movsd xmm3, [r11 + r15*8]
    mulsd xmm3, xmm1
    
    xorpd xmm2, xmm2    # sum = 0
    xor r14, r14        # k = 0
.L_k_d:
    cmp r14, rsi
    jge .L_store_d
    
    # Load tmp[i][k] = tmp[i*nj + k]
    mov r15, r12
    imul r15, rsi
    add r15, r14
    movsd xmm4, [r8 + r15*8]
    
    # Load C[k][j] = C[k*nl + j]
    mov r15, r14
    imul r15, rcx
    add r15, r13
    movsd xmm5, [r10 + r15*8]
    
    # Accumulate: sum += tmp[i][k] * C[k][j]
    mulsd xmm4, xmm5
    addsd xmm2, xmm4
    
    inc r14
    jmp .L_k_d
    
.L_store_d:
    # Compute D[i][j] = beta*D[i][j] + sum and store back
    addsd xmm3, xmm2
    mov r15, r12
    imul r15, rcx
    add r15, r13
    movsd [r11 + r15*8], xmm3
    
    inc r13
    jmp .L_j_d
    
.L_next_i_d:
    inc r12
    jmp .L_i_d
    
.L_done_d:
    
    # Restore callee-saved registers
    pop r15
    pop r14
    pop r13
    pop r12
    ret
