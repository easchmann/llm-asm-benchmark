.globl mm3

mm3:
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # [rbp+16] = A, [rbp+24] = B, [rbp+32] = F, [rbp+40] = C, [rbp+48] = D, [rbp+56] = G
    
    push rbp
    mov rbp, rsp
    
    # Save callee-saved registers
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 56
    
    # Save dimensions in callee-saved registers
    mov r12, rdi        # r12 = ni
    mov r13, rsi        # r13 = nj
    mov r14, rdx        # r14 = nk
    mov r15, rcx        # r15 = nl
    mov rbx, r8         # rbx = nm
    
    # Save pointers to local stack space
    # [rsp+0] = A, [rsp+8] = B, [rsp+16] = E, [rsp+24] = F, [rsp+32] = C, [rsp+40] = D, [rsp+48] = G
    
    mov r8, [rbp+16]    # r8 = A
    mov r10, [rbp+24]   # r10 = B
    mov r11, [rbp+32]   # r11 = F
    mov [rsp+0], r8     # save A
    mov [rsp+8], r10    # save B
    mov [rsp+16], r9    # save E
    mov [rsp+24], r11   # save F
    
    mov r8, [rbp+40]    # r8 = C
    mov r10, [rbp+48]   # r10 = D
    mov r11, [rbp+56]   # r11 = G
    mov [rsp+32], r8    # save C
    mov [rsp+40], r10   # save D
    mov [rsp+48], r11   # save G
    
    # === STEP 1: E = A * B ===
    # E[i*nj+j] = sum_k A[i*nk+k] * B[k*nj+j]
    
    xor rax, rax        # i = 0
.L_ab_i:
    cmp rax, r12
    jge .L_ab_done
    
    xor rcx, rcx        # j = 0
.L_ab_j:
    cmp rcx, r13
    jge .L_ab_i_next
    
    xorpd xmm0, xmm0    # sum = 0.0
    xor rdx, rdx        # k = 0
    
.L_ab_k:
    cmp rdx, r14
    jge .L_ab_store
    
    # Load A[i*nk+k]
    mov rsi, rax
    imul rsi, r14
    add rsi, rdx
    mov r10, [rsp+0]
    movsd xmm1, [r10+rsi*8]
    
    # Load B[k*nj+j]
    mov rsi, rdx
    imul rsi, r13
    add rsi, rcx
    mov r10, [rsp+8]
    movsd xmm2, [r10+rsi*8]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc rdx
    jmp .L_ab_k
    
.L_ab_store:
    mov rsi, rax
    imul rsi, r13
    add rsi, rcx
    mov r10, [rsp+16]
    movsd [r10+rsi*8], xmm0
    
    inc rcx
    jmp .L_ab_j
    
.L_ab_i_next:
    inc rax
    jmp .L_ab_i
    
.L_ab_done:
    # === STEP 2: F = C * D ===
    # F[i*nl+j] = sum_k C[i*nm+k] * D[k*nl+j]
    
    xor rax, rax        # i = 0 (over nj)
.L_cd_i:
    cmp rax, r13
    jge .L_cd_done
    
    xor rcx, rcx        # j = 0 (over nl)
.L_cd_j:
    cmp rcx, r15
    jge .L_cd_i_next
    
    xorpd xmm0, xmm0    # sum = 0.0
    xor rdx, rdx        # k = 0 (over nm)
    
.L_cd_k:
    cmp rdx, rbx
    jge .L_cd_store
    
    # Load C[i*nm+k]
    mov rsi, rax
    imul rsi, rbx
    add rsi, rdx
    mov r10, [rsp+32]
    movsd xmm1, [r10+rsi*8]
    
    # Load D[k*nl+j]
    mov rsi, rdx
    imul rsi, r15
    add rsi, rcx
    mov r10, [rsp+40]
    movsd xmm2, [r10+rsi*8]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc rdx
    jmp .L_cd_k
    
.L_cd_store:
    mov rsi, rax
    imul rsi, r15
    add rsi, rcx
    mov r10, [rsp+24]
    movsd [r10+rsi*8], xmm0
    
    inc rcx
    jmp .L_cd_j
    
.L_cd_i_next:
    inc rax
    jmp .L_cd_i
    
.L_cd_done:
    # === STEP 3: G = E * F ===
    # G[i*nl+j] = sum_k E[i*nj+k] * F[k*nl+j]
    
    xor rax, rax        # i = 0 (over ni)
.L_ef_i:
    cmp rax, r12
    jge .L_ef_done
    
    xor rcx, rcx        # j = 0 (over nl)
.L_ef_j:
    cmp rcx, r15
    jge .L_ef_i_next
    
    xorpd xmm0, xmm0    # sum = 0.0
    xor rdx, rdx        # k = 0 (over nj)
    
.L_ef_k:
    cmp rdx, r13
    jge .L_ef_store
    
    # Load E[i*nj+k]
    mov rsi, rax
    imul rsi, r13
    add rsi, rdx
    mov r10, [rsp+16]
    movsd xmm1, [r10+rsi*8]
    
    # Load F[k*nl+j]
    mov rsi, rdx
    imul rsi, r15
    add rsi, rcx
    mov r10, [rsp+24]
    movsd xmm2, [r10+rsi*8]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc rdx
    jmp .L_ef_k
    
.L_ef_store:
    mov rsi, rax
    imul rsi, r15
    add rsi, rcx
    mov r10, [rsp+48]
    movsd [r10+rsi*8], xmm0
    
    inc rcx
    jmp .L_ef_j
    
.L_ef_i_next:
    inc rax
    jmp .L_ef_i
    
.L_ef_done:
    # Restore and return
    add rsp, 56
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
