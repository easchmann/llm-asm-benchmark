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
    
    mov rbx, r8         # rbx = tmp
    mov r10, r9         # r10 = A
    mov r11, [rbp+16]   # r11 = B
    mov r8, [rbp+24]    # r8 = C
    mov r9, [rbp+32]    # r9 = D
    
    # First phase: compute tmp = alpha * A * B
    # Loop over i (rows of tmp)
    xor rax, rax        # i = 0
.loop_i_tmp:
    cmp rax, r12
    jge .phase2_start
    
    # Loop over j (columns of tmp)
    xor rcx, rcx        # j = 0
.loop_j_tmp:
    cmp rcx, r13
    jge .loop_i_tmp_next
    
    # Compute tmp[i][j] = alpha * sum_k(A[i][k] * B[k][j])
    pxor xmm2, xmm2     # accumulator = 0.0
    
    # Loop over k
    xor rdx, rdx        # k = 0
.loop_k_tmp:
    cmp rdx, r14
    jge .k_tmp_done
    
    # Load A[i][k]
    mov rsi, rax
    imul rsi, r14
    add rsi, rdx
    movsd xmm3, [r10+rsi*8]
    
    # Load B[k][j]
    mov rsi, rdx
    imul rsi, r13
    add rsi, rcx
    movsd xmm4, [r11+rsi*8]
    
    # Multiply and accumulate
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc rdx
    jmp .loop_k_tmp
    
.k_tmp_done:
    # Multiply by alpha
    movsd xmm3, [rsp]   # load alpha
    mulsd xmm2, xmm3
    
    # Store tmp[i][j]
    mov rsi, rax
    imul rsi, r13
    add rsi, rcx
    movsd [rbx+rsi*8], xmm2
    
    inc rcx
    jmp .loop_j_tmp
    
.loop_i_tmp_next:
    inc rax
    jmp .loop_i_tmp
    
.phase2_start:
    # Second phase: compute D = beta * D + tmp * C
    # Loop over i (rows of D)
    xor rax, rax        # i = 0
.loop_i_d:
    cmp rax, r12
    jge .done
    
    # Loop over j (columns of D)
    xor rcx, rcx        # j = 0
.loop_j_d:
    cmp rcx, r15
    jge .loop_i_d_next
    
    # Load D[i][j]
    mov rsi, rax
    imul rsi, r15
    add rsi, rcx
    movsd xmm2, [r9+rsi*8]
    
    # Multiply D[i][j] by beta
    movsd xmm3, [rsp+8] # load beta
    mulsd xmm2, xmm3
    
    # Compute sum_k(tmp[i][k] * C[k][j])
    pxor xmm4, xmm4     # accumulator = 0.0
    
    xor rdx, rdx        # k = 0
.loop_k_d:
    cmp rdx, r13
    jge .k_d_done
    
    # Load tmp[i][k]
    mov rsi, rax
    imul rsi, r13
    add rsi, rdx
    movsd xmm5, [rbx+rsi*8]
    
    # Load C[k][j]
    mov rsi, rdx
    imul rsi, r15
    add rsi, rcx
    movsd xmm6, [r8+rsi*8]
    
    # Multiply and accumulate
    mulsd xmm5, xmm6
    addsd xmm4, xmm5
    
    inc rdx
    jmp .loop_k_d
    
.k_d_done:
    # Add to beta * D[i][j]
    addsd xmm2, xmm4
    
    # Store D[i][j]
    mov rsi, rax
    imul rsi, r15
    add rsi, rcx
    movsd [r9+rsi*8], xmm2
    
    inc rcx
    jmp .loop_j_d
    
.loop_i_d_next:
    inc rax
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
