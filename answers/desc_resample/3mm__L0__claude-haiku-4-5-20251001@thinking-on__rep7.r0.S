.globl mm3
mm3:
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Save loop-invariant values
    mov rbx, rdi        # ni
    mov r12, rsi        # nj
    mov r13, rdx        # nk
    mov r14, rcx        # nl
    mov r15, r8         # nm
    # r9 is already E
    
    # First computation: E = A * B
    xor r8, r8          # i = 0
loop_e_i:
    cmp r8, rbx
    jge end_e_i
    
    xor r10, r10        # j = 0
loop_e_j:
    cmp r10, r12
    jge end_e_j
    
    # Compute byte index for E[i*nj + j]
    mov rax, r8
    imul rax, r12
    add rax, r10
    sal rax, 3
    
    # E[i*nj + j] = 0.0
    xorpd xmm0, xmm0
    movsd [r9 + rax], xmm0
    
    xor r11, r11        # k = 0
loop_e_k:
    cmp r11, r13
    jge end_e_k
    
    # Load A[i*nk + k]
    mov rcx, r8
    imul rcx, r13
    add rcx, r11
    sal rcx, 3
    mov rsi, [rsp+48]   # A pointer
    movsd xmm1, [rsi + rcx]
    
    # Load B[k*nj + j]
    mov rcx, r11
    imul rcx, r12
    add rcx, r10
    sal rcx, 3
    mov rsi, [rsp+56]   # B pointer
    movsd xmm2, [rsi + rcx]
    
    # Multiply
    mulsd xmm1, xmm2
    
    # Load E[i*nj + j]
    mov rcx, r8
    imul rcx, r12
    add rcx, r10
    sal rcx, 3
    movsd xmm0, [r9 + rcx]
    
    # Add and store
    addsd xmm0, xmm1
    movsd [r9 + rcx], xmm0
    
    inc r11
    jmp loop_e_k
end_e_k:
    
    inc r10
    jmp loop_e_j
end_e_j:
    
    inc r8
    jmp loop_e_i
end_e_i:
    
    # Second computation: F = C * D
    xor r8, r8          # i = 0
loop_f_i:
    cmp r8, r12         # nj
    jge end_f_i
    
    xor r10, r10        # j = 0
loop_f_j:
    cmp r10, r14        # nl
    jge end_f_j
    
    # Compute byte index for F[i*nl + j]
    mov rax, r8
    imul rax, r14
    add rax, r10
    sal rax, 3
    
    # Get F pointer and initialize F[i*nl + j] = 0.0
    mov rsi, [rsp+64]   # F pointer
    xorpd xmm0, xmm0
    movsd [rsi + rax], xmm0
    
    xor r11, r11        # k = 0
loop_f_k:
    cmp r11, r15        # nm
    jge end_f_k
    
    # Load C[i*nm + k]
    mov rcx, r8
    imul rcx, r15
    add rcx, r11
    sal rcx, 3
    mov rax, [rsp+72]   # C pointer
    movsd xmm1, [rax + rcx]
    
    # Load D[k*nl + j]
    mov rcx, r11
    imul rcx, r14
    add rcx, r10
    sal rcx, 3
    mov rax, [rsp+80]   # D pointer
    movsd xmm2, [rax + rcx]
    
    # Multiply
    mulsd xmm1, xmm2
    
    # Load F[i*nl + j]
    mov rcx, r8
    imul rcx, r14
    add rcx, r10
    sal rcx, 3
    mov rax, [rsp+64]   # F pointer
    movsd xmm0, [rax + rcx]
    
    # Add and store
    addsd xmm0, xmm1
    movsd [rax + rcx], xmm0
    
    inc r11
    jmp loop_f_k
end_f_k:
    
    inc r10
    jmp loop_f_j
end_f_j:
    
    inc r8
    jmp loop_f_i
end_f_i:
    
    # Third computation: G = E * F
    xor r8, r8          # i = 0
loop_g_i:
    cmp r8, rbx         # ni
    jge end_g_i
    
    xor r10, r10        # j = 0
loop_g_j:
    cmp r10, r14        # nl
    jge end_g_j
    
    # Compute byte index for G[i*nl + j]
    mov rax, r8
    imul rax, r14
    add rax, r10
    sal rax, 3
    
    # Get G pointer and initialize G[i*nl + j] = 0.0
    mov rsi, [rsp+88]   # G pointer
    xorpd xmm0, xmm0
    movsd [rsi + rax], xmm0
    
    xor rcx, rcx        # k = 0
loop_g_k:
    cmp rcx, r12        # nj
    jge end_g_k
    
    # Load E[i*nj + k]
    mov r11, r8
    imul r11, r12
    add r11, rcx
    sal r11, 3
    movsd xmm1, [r9 + r11]
    
    # Load F[k*nl + j]
    mov r11, rcx
    imul r11, r14
    add r11, r10
    sal r11, 3
    mov rax, [rsp+64]   # F pointer
    movsd xmm2, [rax + r11]
    
    # Multiply
    mulsd xmm1, xmm2
    
    # Load G[i*nl + j]
    mov r11, r8
    imul r11, r14
    add r11, r10
    sal r11, 3
    mov rax, [rsp+88]   # G pointer
    movsd xmm0, [rax + r11]
    
    # Add and store
    addsd xmm0, xmm1
    movsd [rax + r11], xmm0
    
    inc rcx
    jmp loop_g_k
end_g_k:
    
    inc r10
    jmp loop_g_j
end_g_j:
    
    inc r8
    jmp loop_g_i
end_g_i:
    
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
