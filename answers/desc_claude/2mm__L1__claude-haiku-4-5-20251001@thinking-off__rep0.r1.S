.globl mm2
.text

mm2:
    # Arguments (System V x86-64 calling convention):
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # xmm0 = alpha
    # xmm1 = beta
    # r8 = tmp
    # r9 = A
    # [rsp+8] = B
    # [rsp+16] = C
    # [rsp+24] = D
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Save arguments
    mov r12, rdi        # ni
    mov r13, rsi        # nj
    mov r14, rdx        # nk
    mov r15, rcx        # nl
    
    sub rsp, 32
    movsd [rsp], xmm0   # save alpha at rsp+0
    movsd [rsp+8], xmm1 # save beta at rsp+8
    
    mov rbx, [rbp+16]   # B
    mov r10, [rbp+24]   # C
    mov r11, [rbp+32]   # D
    
    # First phase: compute tmp = alpha * A * B
    # Loop over i (rows of tmp)
    xor r8d, r8d        # i = 0
.loop_i_tmp:
    cmp r8d, r12d
    jge .phase2_start
    
    # Loop over j (columns of tmp)
    xor r9d, r9d        # j = 0
.loop_j_tmp:
    cmp r9d, r13d
    jge .loop_i_tmp_next
    
    # Compute tmp[i][j] = alpha * sum_k(A[i][k] * B[k][j])
    pxor xmm2, xmm2     # accumulator = 0.0
    
    # Loop over k
    xor r10d, r10d      # k = 0
.loop_k_tmp:
    cmp r10d, r14d
    jge .k_tmp_done
    
    # Load A[i][k]
    mov rax, r8
    imul rax, r14
    add rax, r10
    movsd xmm3, [r9+rax*8]
    
    # Load B[k][j]
    mov rax, r10
    imul rax, r13
    add rax, r9
    movsd xmm4, [rbx+rax*8]
    
    # Multiply and accumulate
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r10d
    jmp .loop_k_tmp
    
.k_tmp_done:
    # Multiply by alpha
    movsd xmm3, [rsp]   # load alpha
    mulsd xmm2, xmm3
    
    # Store tmp[i][j]
    mov rax, r8
    imul rax, r13
    add rax, r9
    movsd [r8+rax*8], xmm2
    
    inc r9d
    jmp .loop_j_tmp
    
.loop_i_tmp_next:
    inc r8d
    jmp .loop_i_tmp
    
.phase2_start:
    # Second phase: compute D = beta * D + tmp * C
    # Loop over i (rows of D)
    xor r8d, r8d        # i = 0
.loop_i_d:
    cmp r8d, r12d
    jge .done
    
    # Loop over j (columns of D)
    xor r9d, r9d        # j = 0
.loop_j_d:
    cmp r9d, r15d
    jge .loop_i_d_next
    
    # Load D[i][j]
    mov rax, r8
    imul rax, r15
    add rax, r9
    movsd xmm2, [r11+rax*8]
    
    # Multiply D[i][j] by beta
    movsd xmm3, [rsp+8] # load beta
    mulsd xmm2, xmm3
    
    # Compute sum_k(tmp[i][k] * C[k][j])
    pxor xmm4, xmm4     # accumulator = 0.0
    
    xor r10d, r10d      # k = 0
.loop_k_d:
    cmp r10d, r13d
    jge .k_d_done
    
    # Load tmp[i][k]
    mov rax, r8
    imul rax, r13
    add rax, r10
    movsd xmm5, [r8+rax*8]
    
    # Load C[k][j]
    mov rax, r10
    imul rax, r15
    add rax, r9
    movsd xmm6, [r10+rax*8]
    
    # Multiply and accumulate
    mulsd xmm5, xmm6
    addsd xmm4, xmm5
    
    inc r10d
    jmp .loop_k_d
    
.k_d_done:
    # Add to beta * D[i][j]
    addsd xmm2, xmm4
    
    # Store D[i][j]
    mov rax, r8
    imul rax, r15
    add rax, r9
    movsd [r11+rax*8], xmm2
    
    inc r9d
    jmp .loop_j_d
    
.loop_i_d_next:
    inc r8d
    jmp .loop_i_d
    
.done:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
