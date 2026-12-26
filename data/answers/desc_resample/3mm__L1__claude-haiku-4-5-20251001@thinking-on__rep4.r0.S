.globl mm3
mm3:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24
    
    mov [rsp], r9       # Save E pointer
    mov [rsp+8], rcx    # Save nl
    mov [rsp+16], r8    # Save nm
    
    mov r10, [rsp+72]   # A pointer
    mov r11, [rsp+80]   # B pointer
    mov r12, [rsp+88]   # F pointer
    mov r13, [rsp+96]   # C pointer
    mov r14, [rsp+104]  # D pointer
    mov r15, [rsp+112]  # G pointer
    
    # Compute E = A * B (ni x nk) * (nk x nj) = ni x nj
    xor rax, rax        # i = 0
.loop_e_i:
    cmp rax, rdi
    jge .done_e
    xor rbx, rbx        # j = 0
.loop_e_j:
    cmp rbx, rsi
    jge .next_e_i
    xorpd xmm0, xmm0
    xor rcx, rcx        # k = 0
.loop_e_k:
    cmp rcx, rdx
    jge .store_e
    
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
    jmp .loop_e_k
    
.store_e:
    mov r8, rax
    imul r8, rsi
    add r8, rbx
    mov r9, [rsp]
    movsd [r9 + r8*8], xmm0
    inc rbx
    jmp .loop_e_j
    
.next_e_i:
    inc rax
    jmp .loop_e_i
.done_e:
    
    # Compute F = C * D (nj x nm) * (nm x nl) = nj x nl
    xor rax, rax        # i = 0
.loop_f_i:
    cmp rax, rsi
    jge .done_f
    xor rbx, rbx        # j = 0
.loop_f_j:
    mov rcx, [rsp+8]
    cmp rbx, rcx
    jge .next_f_i
    xorpd xmm0, xmm0
    xor r10, r10        # k = 0
.loop_f_k:
    mov r8, [rsp+16]
    cmp r10, r8
    jge .store_f
    
    mov r9, rax
    imul r9, r8
    add r9, r10
    movsd xmm1, [r13 + r9*8]
    
    mov r9, r10
    mov rcx, [rsp+8]
    imul r9, rcx
    add r9, rbx
    movsd xmm2, [r14 + r9*8]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    inc r10
    jmp .loop_f_k
    
.store_f:
    mov r9, rax
    mov rcx, [rsp+8]
    imul r9, rcx
    add r9, rbx
    movsd [r12 + r9*8], xmm0
    inc rbx
    jmp .loop_f_j
    
.next_f_i:
    inc rax
    jmp .loop_f_i
.done_f:
    
    # Compute G = E * F (ni x nj) * (nj x nl) = ni x nl
    xor rax, rax        # i = 0
.loop_g_i:
    cmp rax, rdi
    jge .done_g
    xor rbx, rbx        # j = 0
.loop_g_j:
    mov rcx, [rsp+8]
    cmp rbx, rcx
    jge .next_g_i
    xorpd xmm0, xmm0
    xor r10, r10        # k = 0
.loop_g_k:
    cmp r10, rsi
    jge .store_g
    
    mov r9, [rsp]
    mov r8, rax
    imul r8, rsi
    add r8, r10
    movsd xmm1, [r9 + r8*8]
    
    mov r8, r10
    mov rcx, [rsp+8]
    imul r8, rcx
    add r8, rbx
    movsd xmm2, [r12 + r8*8]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    inc r10
    jmp .loop_g_k
    
.store_g:
    mov r8, rax
    mov rcx, [rsp+8]
    imul r8, rcx
    add r8, rbx
    movsd [r15 + r8*8], xmm0
    inc rbx
    jmp .loop_g_j
    
.next_g_i:
    inc rax
    jmp .loop_g_i
.done_g:
    
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
