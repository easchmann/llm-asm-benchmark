.globl mm3
mm3:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Arguments in registers:
    # rdi: ni
    # rsi: nj
    # rdx: nk
    # rcx: nl
    # r8: nm
    # r9: E (output pointer)
    
    # Arguments on stack:
    # [rbp+16]: A (input)
    # [rbp+24]: B (input)
    # [rbp+32]: F (output)
    # [rbp+40]: C (input)
    # [rbp+48]: D (input)
    # [rbp+56]: G (output)
    
    # Save dimensions in callee-saved registers
    mov r12, rdi  # r12 = ni
    mov r13, rsi  # r13 = nj
    mov r14, rdx  # r14 = nk
    mov r15, rcx  # r15 = nl
    # r8 = nm (already here)
    # r9 = E (already here)
    
    # ============================================
    # Compute E = A * B (ni x nk) * (nk x nj)
    # E[i*nj + j] = sum(A[i*nk + k] * B[k*nj + j])
    # ============================================
    xor r10, r10  # i = 0
.L_ab_i_loop:
    cmp r10, r12
    jge .L_ab_i_done
    
    xor r11, r11  # j = 0
.L_ab_j_loop:
    cmp r11, r13
    jge .L_ab_j_done
    
    pxor xmm0, xmm0  # accumulator = 0.0
    xor rbx, rbx  # k = 0
.L_ab_k_loop:
    cmp rbx, r14
    jge .L_ab_k_done
    
    # Load A[i*nk + k]
    mov rax, r10
    imul rax, r14
    add rax, rbx
    shl rax, 3
    mov rcx, [rbp+16]
    movsd xmm1, [rcx+rax]
    
    # Load B[k*nj + j]
    mov rax, rbx
    imul rax, r13
    add rax, r11
    shl rax, 3
    mov rcx, [rbp+24]
    movsd xmm2, [rcx+rax]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc rbx
    jmp .L_ab_k_loop
    
.L_ab_k_done:
    # Store E[i*nj + j]
    mov rax, r10
    imul rax, r13
    add rax, r11
    shl rax, 3
    movsd [r9+rax], xmm0
    
    inc r11
    jmp .L_ab_j_loop
    
.L_ab_j_done:
    inc r10
    jmp .L_ab_i_loop
    
.L_ab_i_done:
    
    # ============================================
    # Compute F = C * D (nj x nm) * (nm x nl)
    # F[j*nl + l] = sum(C[j*nm + m] * D[m*nl + l])
    # ============================================
    xor r10, r10  # j = 0
.L_cd_j_loop:
    cmp r10, r13
    jge .L_cd_j_done
    
    xor r11, r11  # l = 0
.L_cd_l_loop:
    cmp r11, r15
    jge .L_cd_l_done
    
    pxor xmm0, xmm0  # accumulator = 0.0
    xor rbx, rbx  # m = 0
.L_cd_m_loop:
    cmp rbx, r8
    jge .L_cd_m_done
    
    # Load C[j*nm + m]
    mov rax, r10
    imul rax, r8
    add rax, rbx
    shl rax, 3
    mov rcx, [rbp+40]
    movsd xmm1, [rcx+rax]
    
    # Load D[m*nl + l]
    mov rax, rbx
    imul rax, r15
    add rax, r11
    shl rax, 3
    mov rcx, [rbp+48]
    movsd xmm2, [rcx+rax]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc rbx
    jmp .L_cd_m_loop
    
.L_cd_m_done:
    # Store F[j*nl + l]
    mov rax, r10
    imul rax, r15
    add rax, r11
    shl rax, 3
    mov rcx, [rbp+32]
    movsd [rcx+rax], xmm0
    
    inc r11
    jmp .L_cd_l_loop
    
.L_cd_l_done:
    inc r10
    jmp .L_cd_j_loop
    
.L_cd_j_done:
    
    # ============================================
    # Compute G = E * F (ni x nj) * (nj x nl)
    # G[i*nl + l] = sum(E[i*nj + j] * F[j*nl + l])
    # ============================================
    xor r10, r10  # i = 0
.L_ef_i_loop:
    cmp r10, r12
    jge .L_ef_i_done
    
    xor r11, r11  # l = 0
.L_ef_l_loop:
    cmp r11, r15
    jge .L_ef_l_done
    
    pxor xmm0, xmm0  # accumulator = 0.0
    xor rbx, rbx  # j = 0
.L_ef_j_loop:
    cmp rbx, r13
    jge .L_ef_j_done
    
    # Load E[i*nj + j]
    mov rax, r10
    imul rax, r13
    add rax, rbx
    shl rax, 3
    movsd xmm1, [r9+rax]
    
    # Load F[j*nl + l]
    mov rax, rbx
    imul rax, r15
    add rax, r11
    shl rax, 3
    mov rcx, [rbp+32]
    movsd xmm2, [rcx+rax]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc rbx
    jmp .L_ef_j_loop
    
.L_ef_j_done:
    # Store G[i*nl + l]
    mov rax, r10
    imul rax, r15
    add rax, r11
    shl rax, 3
    mov rcx, [rbp+56]
    movsd [rcx+rax], xmm0
    
    inc r11
    jmp .L_ef_l_loop
    
.L_ef_l_done:
    inc r10
    jmp .L_ef_i_loop
    
.L_ef_i_done:
    
    # Restore registers and return
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    
    leave
    ret
