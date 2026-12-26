.text
.globl mm3

mm3:
    push rbp
    mov rbp, rsp
    
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # [rbp+16] = A, [rbp+24] = B, [rbp+32] = F
    # [rbp+40] = C, [rbp+48] = D, [rbp+56] = G
    
    mov r10, [rbp+16]   # A
    mov r11, [rbp+24]   # B
    mov r12, [rbp+32]   # F
    mov r13, [rbp+40]   # C
    mov r14, [rbp+48]   # D
    mov r15, [rbp+56]   # G
    
    # Save nl and nm on stack
    sub rsp, 32
    mov [rsp], rcx      # nl
    mov [rsp+8], r8     # nm
    
    # First loop: E = A * B
    xor rax, rax
.L1_i_loop:
    cmp rax, rdi
    jge .L1_i_end
    
    xor rbx, rbx
.L1_j_loop:
    cmp rbx, rsi
    jge .L1_j_end
    
    xorpd xmm0, xmm0
    xor rcx, rcx
.L1_k_loop:
    cmp rcx, rdx
    jge .L1_k_end
    
    mov r8, rax
    imul r8, rdx
    add r8, rcx
    movsd xmm1, [r10 + r8*8]
    
    mov r8, rcx
    imul r8, rsi
    add r8, rbx
    movsd xmm2, [r11 + r8*8]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc rcx
    jmp .L1_k_loop
.L1_k_end:
    
    mov r8, rax
    imul r8, rsi
    add r8, rbx
    movsd [r9 + r8*8], xmm0
    
    inc rbx
    jmp .L1_j_loop
.L1_j_end:
    
    inc rax
    jmp .L1_i_loop
.L1_i_end:
    
    # Second loop: F = C * D
    xor rax, rax
.L2_i_loop:
    cmp rax, rsi
    jge .L2_i_end
    
    xor rbx, rbx
.L2_j_loop:
    mov rcx, [rsp]
    cmp rbx, rcx
    jge .L2_j_end
    
    xorpd xmm0, xmm0
    xor r8, r8
.L2_k_loop:
    mov rcx, [rsp+8]
    cmp r8, rcx
    jge .L2_k_end
    
    mov rcx, rax
    imul rcx, [rsp+8]
    add rcx, r8
    movsd xmm1, [r13 + rcx*8]
    
    mov rcx, r8
    imul rcx, [rsp]
    add rcx, rbx
    movsd xmm2, [r14 + rcx*8]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r8
    jmp .L2_k_loop
.L2_k_end:
    
    mov rcx, rax
    imul rcx, [rsp]
    add rcx, rbx
    movsd [r12 + rcx*8], xmm0
    
    inc rbx
    jmp .L2_j_loop
.L2_j_end:
    
    inc rax
    jmp .L2_i_loop
.L2_i_end:
    
    # Third loop: G = E * F
    xor rax, rax
.L3_i_loop:
    cmp rax, rdi
    jge .L3_i_end
    
    xor rbx, rbx
.L3_j_loop:
    mov rcx, [rsp]
    cmp rbx, rcx
    jge .L3_j_end
    
    xorpd xmm0, xmm0
    xor rcx, rcx
.L3_k_loop:
    cmp rcx, rsi
    jge .L3_k_end
    
    mov r8, rax
    imul r8, rsi
    add r8, rcx
    movsd xmm1, [r9 + r8*8]
    
    mov r8, rcx
    imul r8, [rsp]
    add r8, rbx
    movsd xmm2, [r12 + r8*8]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc rcx
    jmp .L3_k_loop
.L3_k_end:
    
    mov r8, rax
    imul r8, [rsp]
    add r8, rbx
    movsd [r15 + r8*8], xmm0
    
    inc rbx
    jmp .L3_j_loop
.L3_j_end:
    
    inc rax
    jmp .L3_i_loop
.L3_i_end:
    
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    
    pop rbp
    ret
