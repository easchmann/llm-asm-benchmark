.globl mm3
.type mm3, @function
mm3:
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # [rsp+8] = A, [rsp+16] = B, [rsp+24] = F, [rsp+32] = C, [rsp+40] = D, [rsp+48] = G
    
    push rbp
    mov rbp, rsp
    sub rsp, 64
    
    # Save arguments
    mov [rsp], rdi           # ni
    mov [rsp+8], rsi         # nj
    mov [rsp+16], rdx        # nk
    mov [rsp+24], rcx        # nl
    mov [rsp+32], r8         # nm
    mov [rsp+40], r9         # E
    
    # Load and save stack arguments
    mov r10, [rbp+16]        # A
    mov r11, [rbp+24]        # B
    mov r12, [rbp+32]        # F
    mov r13, [rbp+40]        # C
    mov r14, [rbp+48]        # D
    mov r15, [rbp+56]        # G
    
    mov [rsp+48], r10        # A
    mov [rsp+56], r11        # B
    
    # Compute E = A * B (ni x nk) * (nk x nj) = (ni x nj)
    xor rax, rax             # i = 0
.ab_i_loop:
    cmp [rsp], rax
    jge .cd_start
    
    xor rbx, rbx             # j = 0
.ab_j_loop:
    cmp [rsp+8], rbx
    jge .ab_i_next
    
    xorpd xmm0, xmm0         # sum = 0
    xor rcx, rcx             # k = 0
.ab_k_loop:
    cmp [rsp+16], rcx
    jge .ab_sum_store
    
    # A[i*nk + k]
    mov rdx, rax
    imul rdx, [rsp+16]
    add rdx, rcx
    mov r10, [rsp+48]
    movsd xmm1, [r10 + rdx*8]
    
    # B[k*nj + j]
    mov rdx, rcx
    imul rdx, [rsp+8]
    add rdx, rbx
    mov r10, [rsp+56]
    movsd xmm2, [r10 + rdx*8]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc rcx
    jmp .ab_k_loop
    
.ab_sum_store:
    # E[i*nj + j] = sum
    mov rdx, rax
    imul rdx, [rsp+8]
    add rdx, rbx
    mov r10, [rsp+40]
    movsd [r10 + rdx*8], xmm0
    
    inc rbx
    jmp .ab_j_loop
    
.ab_i_next:
    inc rax
    jmp .ab_i_loop
    
    # Compute F = C * D (nj x nm) * (nm x nl) = (nj x nl)
.cd_start:
    xor rax, rax             # i = 0
.cd_i_loop:
    cmp [rsp+8], rax
    jge .ef_start
    
    xor rbx, rbx             # j = 0
.cd_j_loop:
    cmp [rsp+24], rbx
    jge .cd_i_next
    
    xorpd xmm0, xmm0         # sum = 0
    xor rcx, rcx             # k = 0
.cd_k_loop:
    cmp [rsp+32], rcx
    jge .cd_sum_store
    
    # C[i*nm + k]
    mov rdx, rax
    imul rdx, [rsp+32]
    add rdx, rcx
    movsd xmm1, [r13 + rdx*8]
    
    # D[k*nl + j]
    mov rdx, rcx
    imul rdx, [rsp+24]
    add rdx, rbx
    movsd xmm2, [r14 + rdx*8]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc rcx
    jmp .cd_k_loop
    
.cd_sum_store:
    # F[i*nl + j] = sum
    mov rdx, rax
    imul rdx, [rsp+24]
    add rdx, rbx
    movsd [r12 + rdx*8], xmm0
    
    inc rbx
    jmp .cd_j_loop
    
.cd_i_next:
    inc rax
    jmp .cd_i_loop
    
    # Compute G = E * F (ni x nj) * (nj x nl) = (ni x nl)
.ef_start:
    xor rax, rax             # i = 0
.ef_i_loop:
    cmp [rsp], rax
    jge .done
    
    xor rbx, rbx             # j = 0
.ef_j_loop:
    cmp [rsp+24], rbx
    jge .ef_i_next
    
    xorpd xmm0, xmm0         # sum = 0
    xor rcx, rcx             # k = 0
.ef_k_loop:
    cmp [rsp+8], rcx
    jge .ef_sum_store
    
    # E[i*nj + k]
    mov rdx, rax
    imul rdx, [rsp+8]
    add rdx, rcx
    mov r10, [rsp+40]
    movsd xmm1, [r10 + rdx*8]
    
    # F[k*nl + j]
    mov rdx, rcx
    imul rdx, [rsp+24]
    add rdx, rbx
    movsd xmm2, [r12 + rdx*8]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc rcx
    jmp .ef_k_loop
    
.ef_sum_store:
    # G[i*nl + j] = sum
    mov rdx, rax
    imul rdx, [rsp+24]
    add rdx, rbx
    movsd [r15 + rdx*8], xmm0
    
    inc rbx
    jmp .ef_j_loop
    
.ef_i_next:
    inc rax
    jmp .ef_i_loop
    
.done:
    add rsp, 64
    pop rbp
    ret
