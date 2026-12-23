.text
.globl mm3

mm3:
    push rbp
    mov rbp, rsp
    sub rsp, 48
    
    # Save callee-saved registers
    mov [rsp], rbx
    mov [rsp + 8], r12
    mov [rsp + 16], r13
    mov [rsp + 24], r14
    mov [rsp + 32], r15
    
    # Load matrix pointers from stack arguments
    mov r10, [rbp + 16]  # A
    mov r11, [rbp + 24]  # B
    mov r12, [rbp + 32]  # F
    mov r13, [rbp + 40]  # C
    mov r14, [rbp + 48]  # D
    mov r15, [rbp + 56]  # G
    
    # Save nm and nl for later use
    mov [rbp - 8], r8d   # Save nm (r8)
    mov [rbp - 16], ecx  # Save nl (rcx)
    
    # Compute E = A @ B
    # E is ni x nj, A is ni x nk, B is nk x nj
    xor eax, eax        # i = 0
.e_i_loop:
    cmp eax, edi        # i < ni?
    jge .e_done
    
    xor ebx, ebx        # j = 0
.e_j_loop:
    cmp ebx, esi        # j < nj?
    jge .e_j_next
    
    xorpd xmm0, xmm0    # sum = 0
    xor ecx, ecx        # k = 0
.e_k_loop:
    cmp ecx, edx        # k < nk?
    jge .e_k_next
    
    # A[i*nk + k]
    mov r8d, eax
    imul r8d, edx
    add r8d, ecx
    movsd xmm1, [r10 + r8*8]
    
    # B[k*nj + j]
    mov r8d, ecx
    imul r8d, esi
    add r8d, ebx
    movsd xmm2, [r11 + r8*8]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc ecx
    jmp .e_k_loop
    
.e_k_next:
    # E[i*nj + j] = sum
    mov r8d, eax
    imul r8d, esi
    add r8d, ebx
    movsd [r9 + r8*8], xmm0
    
    inc ebx
    jmp .e_j_loop
    
.e_j_next:
    inc eax
    jmp .e_i_loop
    
.e_done:
    # Restore nl for F and G loops
    mov ecx, [rbp - 16]
    
    # Compute F = C @ D
    # F is nj x nl, C is nj x nm, D is nm x nl
    xor eax, eax        # i = 0
.f_i_loop:
    cmp eax, esi        # i < nj?
    jge .f_done
    
    xor ebx, ebx        # j = 0
.f_j_loop:
    cmp ebx, ecx        # j < nl?
    jge .f_j_next
    
    xorpd xmm0, xmm0    # sum = 0
    xor r8d, r8d        # k = 0
.f_k_loop:
    mov r10d, [rbp - 8]  # nm
    cmp r8d, r10d       # k < nm?
    jge .f_k_next
    
    # C[i*nm + k]
    mov r10d, eax
    mov r11d, [rbp - 8]
    imul r10d, r11d
    add r10d, r8d
    movsd xmm1, [r13 + r10*8]
    
    # D[k*nl + j]
    mov r10d, r8d
    imul r10d, ecx
    add r10d, ebx
    movsd xmm2, [r14 + r10*8]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r8d
    jmp .f_k_loop
    
.f_k_next:
    # F[i*nl + j] = sum
    mov r10d, eax
    imul r10d, ecx
    add r10d, ebx
    movsd [r12 + r10*8], xmm0
    
    inc ebx
    jmp .f_j_loop
    
.f_j_next:
    inc eax
    jmp .f_i_loop
    
.f_done:
    # Compute G = E @ F
    # G is ni x nl, E is ni x nj, F is nj x nl
    xor eax, eax        # i = 0
.g_i_loop:
    cmp eax, edi        # i < ni?
    jge .g_done
    
    xor ebx, ebx        # j = 0
.g_j_loop:
    cmp ebx, ecx        # j < nl?
    jge .g_j_next
    
    xorpd xmm0, xmm0    # sum = 0
    xor r8d, r8d        # k = 0
.g_k_loop:
    cmp r8d, esi        # k < nj?
    jge .g_k_next
    
    # E[i*nj + k]
    mov r10d, eax
    imul r10d, esi
    add r10d, r8d
    movsd xmm1, [r9 + r10*8]
    
    # F[k*nl + j]
    mov r10d, r8d
    imul r10d, ecx
    add r10d, ebx
    movsd xmm2, [r12 + r10*8]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r8d
    jmp .g_k_loop
    
.g_k_next:
    # G[i*nl + j] = sum
    mov r10d, eax
    imul r10d, ecx
    add r10d, ebx
    movsd [r15 + r10*8], xmm0
    
    inc ebx
    jmp .g_j_loop
    
.g_j_next:
    inc eax
    jmp .g_i_loop
    
.g_done:
    # Restore callee-saved registers
    mov rbx, [rsp]
    mov r12, [rsp + 8]
    mov r13, [rsp + 16]
    mov r14, [rsp + 24]
    mov r15, [rsp + 32]
    
    leave
    ret
