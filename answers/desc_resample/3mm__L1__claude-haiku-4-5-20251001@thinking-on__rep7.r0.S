.text
.globl mm3

mm3:
    # Save callee-saved registers
    push rbx
    push r12
    push r13
    push r14
    push r15
    push rbp
    
    # Save dimensions
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    mov r10, rdi        # r10 = ni
    mov r11, rsi        # r11 = nj
    mov r12, rdx        # r12 = nk
    mov r13, rcx        # r13 = nl
    mov r14, r8         # r14 = nm
    mov r15, r9         # r15 = E pointer
    
    # Stack after 6 pushes (48 bytes):
    # [rsp+56] = A, [rsp+64] = B, [rsp+72] = F
    # [rsp+80] = C, [rsp+88] = D, [rsp+96] = G
    
    # === Compute E = A * B ===
    # E is ni x nj, A is ni x nk, B is nk x nj
    
    xor rax, rax        # i = 0
.loop_e_i:
    cmp rax, r10        # if i >= ni
    jge .done_e_i
    
    xor rbx, rbx        # j = 0
.loop_e_j:
    cmp rbx, r11        # if j >= nj
    jge .done_e_j
    
    xorpd xmm0, xmm0    # accumulator = 0.0
    xor rcx, rcx        # k = 0
    
.loop_e_k:
    cmp rcx, r12        # if k >= nk
    jge .done_e_k
    
    # E[i*nj+j] += A[i*nk+k] * B[k*nj+j]
    mov rdx, rax
    imul rdx, r12       # i*nk
    add rdx, rcx        # +k
    shl rdx, 3          # *8 (double size)
    mov rsi, [rsp+56]   # A pointer
    movsd xmm1, [rsi + rdx]
    
    mov rdx, rcx
    imul rdx, r11       # k*nj
    add rdx, rbx        # +j
    shl rdx, 3
    mov rsi, [rsp+64]   # B pointer
    movsd xmm2, [rsi + rdx]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc rcx
    jmp .loop_e_k
    
.done_e_k:
    # Store E[i*nj+j]
    mov rdx, rax
    imul rdx, r11
    add rdx, rbx
    shl rdx, 3
    mov rsi, r15        # E pointer
    movsd [rsi + rdx], xmm0
    
    inc rbx
    jmp .loop_e_j
    
.done_e_j:
    inc rax
    jmp .loop_e_i
    
.done_e_i:
    
    # === Compute F = C * D ===
    # F is nj x nl, C is nj x nm, D is nm x nl
    
    xor rax, rax        # i = 0
.loop_f_i:
    cmp rax, r11        # if i >= nj
    jge .done_f_i
    
    xor rbx, rbx        # j = 0
.loop_f_j:
    cmp rbx, r13        # if j >= nl
    jge .done_f_j
    
    xorpd xmm0, xmm0    # accumulator = 0.0
    xor rcx, rcx        # k = 0
    
.loop_f_k:
    cmp rcx, r14        # if k >= nm
    jge .done_f_k
    
    # F[i*nl+j] += C[i*nm+k] * D[k*nl+j]
    mov rdx, rax
    imul rdx, r14       # i*nm
    add rdx, rcx        # +k
    shl rdx, 3
    mov rsi, [rsp+80]   # C pointer
    movsd xmm1, [rsi + rdx]
    
    mov rdx, rcx
    imul rdx, r13       # k*nl
    add rdx, rbx        # +j
    shl rdx, 3
    mov rsi, [rsp+88]   # D pointer
    movsd xmm2, [rsi + rdx]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc rcx
    jmp .loop_f_k
    
.done_f_k:
    # Store F[i*nl+j]
    mov rdx, rax
    imul rdx, r13
    add rdx, rbx
    shl rdx, 3
    mov rsi, [rsp+72]   # F pointer
    movsd [rsi + rdx], xmm0
    
    inc rbx
    jmp .loop_f_j
    
.done_f_j:
    inc rax
    jmp .loop_f_i
    
.done_f_i:
    
    # === Compute G = E * F ===
    # G is ni x nl, E is ni x nj, F is nj x nl
    
    xor rax, rax        # i = 0
.loop_g_i:
    cmp rax, r10        # if i >= ni
    jge .done_g_i
    
    xor rbx, rbx        # j = 0
.loop_g_j:
    cmp rbx, r13        # if j >= nl
    jge .done_g_j
    
    xorpd xmm0, xmm0    # accumulator = 0.0
    xor rcx, rcx        # k = 0
    
.loop_g_k:
    cmp rcx, r11        # if k >= nj
    jge .done_g_k
    
    # G[i*nl+j] += E[i*nj+k] * F[k*nl+j]
    mov rdx, rax
    imul rdx, r11       # i*nj
    add rdx, rcx        # +k
    shl rdx, 3
    mov rsi, r15        # E pointer
    movsd xmm1, [rsi + rdx]
    
    mov rdx, rcx
    imul rdx, r13       # k*nl
    add rdx, rbx        # +j
    shl rdx, 3
    mov rsi, [rsp+72]   # F pointer
    movsd xmm2, [rsi + rdx]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc rcx
    jmp .loop_g_k
    
.done_g_k:
    # Store G[i*nl+j]
    mov rdx, rax
    imul rdx, r13
    add rdx, rbx
    shl rdx, 3
    mov rsi, [rsp+96]   # G pointer
    movsd [rsi + rdx], xmm0
    
    inc rbx
    jmp .loop_g_j
    
.done_g_j:
    inc rax
    jmp .loop_g_i
    
.done_g_i:
    
    # Restore callee-saved registers and return
    pop rbp
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
