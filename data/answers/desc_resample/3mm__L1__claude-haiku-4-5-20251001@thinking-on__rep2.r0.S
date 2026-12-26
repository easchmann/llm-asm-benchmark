.globl mm3
.section .text

mm3:
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E pointer
    # Stack: [rbp+16]=A, [rbp+24]=B, [rbp+32]=F, [rbp+40]=C, [rbp+48]=D, [rbp+56]=G
    
    push rbp
    mov rbp, rsp
    
    push rbx
    push r10
    push r11
    push r12
    push r13
    
    # Compute E = A * B
    xor rbx, rbx        # i = 0
    
loop_e_i:
    cmp rbx, rdi        # i < ni?
    jge loop_e_i_end
    
    xor r10, r10        # j = 0
    
loop_e_j:
    cmp r10, rsi        # j < nj?
    jge loop_e_j_end
    
    xorpd xmm0, xmm0    # accumulator
    xor r11, r11        # k = 0
    
    mov r12, [rbp + 16] # r12 = A pointer
    mov r13, [rbp + 24] # r13 = B pointer
    
loop_e_k:
    cmp r11, rdx        # k < nk?
    jge loop_e_k_end
    
    mov rax, rbx
    imul rax, rdx
    add rax, r11
    movsd xmm1, [r12 + rax*8]
    
    mov rax, r11
    imul rax, rsi
    add rax, r10
    movsd xmm2, [r13 + rax*8]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r11
    jmp loop_e_k

loop_e_k_end:
    mov rax, rbx
    imul rax, rsi
    add rax, r10
    movsd [r9 + rax*8], xmm0
    
    inc r10
    jmp loop_e_j

loop_e_j_end:
    inc rbx
    jmp loop_e_i

loop_e_i_end:
    
    # Compute F = C * D
    xor rbx, rbx        # i = 0
    
loop_f_i:
    cmp rbx, rsi        # i < nj?
    jge loop_f_i_end
    
    xor r10, r10        # j = 0
    
loop_f_j:
    cmp r10, rcx        # j < nl?
    jge loop_f_j_end
    
    xorpd xmm0, xmm0    # accumulator
    xor r11, r11        # k = 0
    
    mov r12, [rbp + 40] # r12 = C pointer
    mov r13, [rbp + 48] # r13 = D pointer
    
loop_f_k:
    cmp r11, r8         # k < nm?
    jge loop_f_k_end
    
    mov rax, rbx
    imul rax, r8
    add rax, r11
    movsd xmm1, [r12 + rax*8]
    
    mov rax, r11
    imul rax, rcx
    add rax, r10
    movsd xmm2, [r13 + rax*8]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r11
    jmp loop_f_k

loop_f_k_end:
    mov rax, rbx
    imul rax, rcx
    add rax, r10
    mov r12, [rbp + 32] # r12 = F pointer
    movsd [r12 + rax*8], xmm0
    
    inc r10
    jmp loop_f_j

loop_f_j_end:
    inc rbx
    jmp loop_f_i

loop_f_i_end:
    
    # Compute G = E * F
    xor rbx, rbx        # i = 0
    
loop_g_i:
    cmp rbx, rdi        # i < ni?
    jge loop_g_i_end
    
    xor r10, r10        # j = 0
    
loop_g_j:
    cmp r10, rcx        # j < nl?
    jge loop_g_j_end
    
    xorpd xmm0, xmm0    # accumulator
    xor r11, r11        # k = 0
    
    mov r12, [rbp + 32] # r12 = F pointer
    
loop_g_k:
    cmp r11, rsi        # k < nj?
    jge loop_g_k_end
    
    mov rax, rbx
    imul rax, rsi
    add rax, r11
    movsd xmm1, [r9 + rax*8]
    
    mov rax, r11
    imul rax, rcx
    add rax, r10
    movsd xmm2, [r12 + rax*8]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r11
    jmp loop_g_k

loop_g_k_end:
    mov rax, rbx
    imul rax, rcx
    add rax, r10
    mov r13, [rbp + 56] # r13 = G pointer
    movsd [r13 + rax*8], xmm0
    
    inc r10
    jmp loop_g_j

loop_g_j_end:
    inc rbx
    jmp loop_g_i

loop_g_i_end:
    
    pop r13
    pop r12
    pop r11
    pop r10
    pop rbx
    pop rbp
    ret
