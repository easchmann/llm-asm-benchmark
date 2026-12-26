.globl mm3
.align 16
mm3:
    push rbp
    mov rbp, rsp
    sub rsp, 64
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Save parameters
    mov [rsp - 8], rdi       # ni
    mov [rsp - 16], rsi      # nj
    mov [rsp - 24], rdx      # nk
    mov [rsp - 32], rcx      # nl
    mov [rsp - 40], r8       # nm
    mov [rsp - 48], r9       # E
    mov r12, [rbp + 16]      # A
    mov r13, [rbp + 24]      # B
    mov r14, [rbp + 32]      # F
    mov r15, [rbp + 40]      # C
    mov rbx, [rbp + 48]      # D
    mov r10, [rbp + 56]      # G
    
    # E = A * B
    mov r8, [rsp - 8]        # ni
    mov rcx, [rsp - 16]      # nj
    mov rdx, [rsp - 24]      # nk
    xor r11, r11
.e_i: cmp r11, r8
    jge .e_done
    xor rax, rax
.e_j: cmp rax, rcx
    jge .e_j_done
    vxorpd xmm0, xmm0, xmm0
    xor rdx, rdx
.e_k: cmp rdx, [rsp - 24]
    jge .e_k_done
    mov rsi, r11
    imul rsi, [rsp - 24]
    add rsi, rdx
    vmovsd xmm1, [r12 + rsi*8]
    mov rsi, rdx
    imul rsi, rcx
    add rsi, rax
    vmovsd xmm2, [r13 + rsi*8]
    vmulsd xmm1, xmm1, xmm2
    vaddsd xmm0, xmm0, xmm1
    inc rdx
    jmp .e_k
.e_k_done:
    mov rsi, r11
    imul rsi, rcx
    add rsi, rax
    vmovsd [[rsp - 48] + rsi*8], xmm0
    inc rax
    jmp .e_j
.e_j_done:
    inc r11
    jmp .e_i
.e_done:
    
    # F = C * D
    mov r8, [rsp - 16]       # nj
    mov rcx, [rsp - 32]      # nl
    mov rdx, [rsp - 40]      # nm
    xor r11, r11
.f_i: cmp r11, r8
    jge .f_done
    xor rax, rax
.f_j: cmp rax, rcx
    jge .f_j_done
    vxorpd xmm0, xmm0, xmm0
    xor rdx, rdx
.f_k: cmp rdx, [rsp - 40]
    jge .f_k_done
    mov rsi, r11
    imul rsi, [rsp - 40]
    add rsi, rdx
    vmovsd xmm1, [r15 + rsi*8]
    mov rsi, rdx
    imul rsi, rcx
    add rsi, rax
    vmovsd xmm2, [rbx + rsi*8]
    vmulsd xmm1, xmm1, xmm2
    vaddsd xmm0, xmm0, xmm1
    inc rdx
    jmp .f_k
.f_k_done:
    mov rsi, r11
    imul rsi, rcx
    add rsi, rax
    vmovsd [r14 + rsi*8], xmm0
    inc rax
    jmp .f_j
.f_j_done:
    inc r11
    jmp .f_i
.f_done:
    
    # G = E * F
    mov r8, [rsp - 8]        # ni
    mov rcx, [rsp - 32]      # nl
    mov rdx, [rsp - 16]      # nj
    xor r11, r11
.g_i: cmp r11, r8
    jge .g_done
    xor rax, rax
.g_j: cmp rax, rcx
    jge .g_j_done
    vxorpd xmm0, xmm0, xmm0
    xor rdx, rdx
.g_k: cmp rdx, [rsp - 16]
    jge .g_k_done
    mov rsi, r11
    imul rsi, [rsp - 16]
    add rsi, rdx
    vmovsd xmm1, [[rsp - 48] + rsi*8]
    mov rsi, rdx
    imul rsi, rcx
    add rsi, rax
    vmovsd xmm2, [r14 + rsi*8]
    vmulsd xmm1, xmm1, xmm2
    vaddsd xmm0, xmm0, xmm1
    inc rdx
    jmp .g_k
.g_k_done:
    mov rsi, r11
    imul rsi, rcx
    add rsi, rax
    vmovsd [r10 + rsi*8], xmm0
    inc rax
    jmp .g_j
.g_j_done:
    inc r11
    jmp .g_i
.g_done:
    
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    add rsp, 64
    pop rbp
    ret
