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
    
    movsd [rsp-8], xmm0   # save alpha
    movsd [rsp-16], xmm1  # save beta
    
    mov rbx, [rbp+16]   # B
    mov r10, [rbp+24]   # C
    mov r11, [rbp+32]   # D
    
    sub rsp, 32
    
    # First phase: compute tmp = alpha * A * B
    # Loop over i (rows of tmp)
    xor r0, r0          # i = 0
.loop_i_tmp:
    cmp r0, r12
    jge .phase2_start
    
    # Loop over j (columns of tmp)
    xor r1, r1          # j = 0
.loop_j_tmp:
    cmp r1, r13
    jge .loop_i_tmp_next
    
    # Compute tmp[i][j] = alpha * sum_k(A[i][k] * B[k][j])
    pxor xmm2, xmm2     # accumulator = 0.0
    
    # Loop over k
    xor r2, r2          # k = 0
.loop_k_tmp:
    cmp r2, r14
    jge .k_tmp_done
    
    # Load A[i][k]
    mov rax, r0
    imul rax, r14
    add rax, r2
    movsd xmm3, [r9+rax*8]
    
    # Load B[k][j]
    mov rax, r2
    imul rax, r13
    add rax, r1
    movsd xmm4, [rbx+rax*8]
    
    # Multiply and accumulate
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r2
    jmp .loop_k_tmp
    
.k_tmp_done:
    # Multiply by alpha
    movsd xmm3, [rsp+24]  # load alpha
    mulsd xmm2, xmm3
    
    # Store tmp[i][j]
    mov rax, r0
    imul rax, r13
    add rax, r1
    movsd [r8+rax*8], xmm2
    
    inc r1
    jmp .loop_j_tmp
    
.loop_i_tmp_next:
    inc r0
    jmp .loop_i_tmp
    
.phase2_start:
    # Second phase: compute D = beta * D + tmp * C
    # Loop over i (rows of D)
    xor r0, r0          # i = 0
.loop_i_d:
    cmp r0, r12
    jge .done
    
    # Loop over j (columns of D)
    xor r1, r1          # j = 0
.loop_j_d:
    cmp r1, r15
    jge .loop_i_d_next
    
    # Load D[i][j]
    mov rax, r0
    imul rax, r15
    add rax, r1
    movsd xmm2, [r11+rax*8]
    
    # Multiply D[i][j] by beta
    movsd xmm3, [rsp+32]  # load beta
    mulsd xmm2, xmm3
    
    # Compute sum_k(tmp[i][k] * C[k][j])
    pxor xmm4, xmm4     # accumulator = 0.0
    
    xor r2, r2          # k = 0
.loop_k_d:
    cmp r2, r13
    jge .k_d_done
    
    # Load tmp[i][k]
    mov rax, r0
    imul rax, r13
    add rax, r2
    movsd xmm5, [r8+rax*8]
    
    # Load C[k][j]
    mov rax, r2
    imul rax, r15
    add rax, r1
    movsd xmm6, [r10+rax*8]
    
    # Multiply and accumulate
    mulsd xmm5, xmm6
    addsd xmm4, xmm5
    
    inc r2
    jmp .loop_k_d
    
.k_d_done:
    # Add to beta * D[i][j]
    addsd xmm2, xmm4
    
    # Store D[i][j]
    mov rax, r0
    imul rax, r15
    add rax, r1
    movsd [r11+rax*8], xmm2
    
    inc r1
    jmp .loop_j_d
    
.loop_i_d_next:
    inc r0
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
