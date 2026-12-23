.globl mm3
.text
mm3:
    push rbp
    mov rbp, rsp
    sub rsp, 128
    
    # Save callee-saved registers
    mov [rsp+0], rbx
    mov [rsp+8], r12
    mov [rsp+16], r13
    mov [rsp+24], r14
    mov [rsp+32], r15
    
    # Load stack arguments (7-12) from caller's frame
    mov r12, [rbp+16]   # A
    mov r13, [rbp+24]   # B
    mov r14, [rbp+32]   # F
    mov r15, [rbp+40]   # C
    mov rax, [rbp+48]   # D
    mov [rsp+40], rax
    mov rax, [rbp+56]   # G
    mov [rsp+48], rax
    
    # Save dimensions to stack for reuse
    mov [rsp+56], rdi   # ni
    mov [rsp+64], rsi   # nj
    mov [rsp+72], rdx   # nk
    mov [rsp+80], rcx   # nl
    mov [rsp+88], r8    # nm
    
    # === Compute E = A * B (ni x nk * nk x nj -> ni x nj) ===
    xor rbx, rbx        # i = 0
.L_ab_i:
    cmp rbx, [rsp+56]   # i < ni?
    jge .L_ab_done
    xor r10, r10        # j = 0
.L_ab_j:
    cmp r10, [rsp+64]   # j < nj?
    jge .L_ab_next_i
    xorpd xmm0, xmm0    # sum = 0.0
    xor r11, r11        # k = 0
.L_ab_k:
    cmp r11, [rsp+72]   # k < nk?
    jge .L_ab_k_done
    mov rax, rbx
    imul rax, [rsp+72]  # i*nk
    add rax, r11        # +k
    shl rax, 3          # *8
    movsd xmm1, [r12+rax]  # A[i*nk+k]
    mov rax, r11
    imul rax, [rsp+64]  # k*nj
    add rax, r10        # +j
    shl rax, 3          # *8
    movsd xmm2, [r13+rax]  # B[k*nj+j]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    inc r11
    jmp .L_ab_k
.L_ab_k_done:
    mov rax, rbx
    imul rax, [rsp+64]  # i*nj
    add rax, r10        # +j
    shl rax, 3          # *8
    movsd [r9+rax], xmm0  # E[i*nj+j]
    inc r10
    jmp .L_ab_j
.L_ab_next_i:
    inc rbx
    jmp .L_ab_i
    
.L_ab_done:
    # === Compute F = C * D (nj x nm * nm x nl -> nj x nl) ===
    xor rbx, rbx        # i = 0
.L_cd_i:
    cmp rbx, [rsp+64]   # i < nj?
    jge .L_cd_done
    xor r10, r10        # j = 0
.L_cd_j:
    cmp r10, [rsp+80]   # j < nl?
    jge .L_cd_next_i
    xorpd xmm0, xmm0    # sum = 0.0
    xor r11, r11        # k = 0
.L_cd_k:
    cmp r11, [rsp+88]   # k < nm?
    jge .L_cd_k_done
    mov rax, rbx
    imul rax, [rsp+88]  # i*nm
    add rax, r11        # +k
    shl rax, 3          # *8
    movsd xmm1, [r15+rax]  # C[i*nm+k]
    mov rax, r11
    imul rax, [rsp+80]  # k*nl
    add rax, r10        # +j
    shl rax, 3          # *8
    mov rcx, [rsp+40]   # D
    movsd xmm2, [rcx+rax]  # D[k*nl+j]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    inc r11
    jmp .L_cd_k
.L_cd_k_done:
    mov rax, rbx
    imul rax, [rsp+80]  # i*nl
    add rax, r10        # +j
    shl rax, 3          # *8
    movsd [r14+rax], xmm0  # F[i*nl+j]
    inc r10
    jmp .L_cd_j
.L_cd_next_i:
    inc rbx
    jmp .L_cd_i
    
.L_cd_done:
    # === Compute G = E * F (ni x nj * nj x nl -> ni x nl) ===
    xor rbx, rbx        # i = 0
.L_ef_i:
    cmp rbx, [rsp+56]   # i < ni?
    jge .L_ef_done
    xor r10, r10        # j = 0
.L_ef_j:
    cmp r10, [rsp+80]   # j < nl?
    jge .L_ef_next_i
    xorpd xmm0, xmm0    # sum = 0.0
    xor r11, r11        # k = 0
.L_ef_k:
    cmp r11, [rsp+64]   # k < nj?
    jge .L_ef_k_done
    mov rax, rbx
    imul rax, [rsp+64]  # i*nj
    add rax, r11        # +k
    shl rax, 3          # *8
    movsd xmm1, [r9+rax]  # E[i*nj+k]
    mov rax, r11
    imul rax, [rsp+80]  # k*nl
    add rax, r10        # +j
    shl rax, 3          # *8
    movsd xmm2, [r14+rax]  # F[k*nl+j]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    inc r11
    jmp .L_ef_k
.L_ef_k_done:
    mov rax, rbx
    imul rax, [rsp+80]  # i*nl
    add rax, r10        # +j
    shl rax, 3          # *8
    mov rcx, [rsp+48]   # G
    movsd [rcx+rax], xmm0  # G[i*nl+j]
    inc r10
    jmp .L_ef_j
.L_ef_next_i:
    inc rbx
    jmp .L_ef_i
    
.L_ef_done:
    # Restore registers
    mov rbx, [rsp+0]
    mov r12, [rsp+8]
    mov r13, [rsp+16]
    mov r14, [rsp+24]
    mov r15, [rsp+32]
    
    mov rsp, rbp
    pop rbp
    ret
