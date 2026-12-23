.globl mm3
mm3:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Save size parameters to callee-saved registers
    mov r10, rdi        # r10 = ni
    mov r11, rsi        # r11 = nj
    mov r12, rdx        # r12 = nk
    mov r13, rcx        # r13 = nl
    mov r14, r8         # r14 = nm
    mov r15, r9         # r15 = E pointer
    
    # Step 1: Compute E = A * B
    # E is ni x nj, A is ni x nk, B is nk x nj
    mov rax, [rbp+16]   # rax = A pointer
    mov rbx, [rbp+24]   # rbx = B pointer
    
    xor rcx, rcx        # i = 0
.loop1_i:
    cmp rcx, r10
    jge .end_step1
    
    xor rdx, rdx        # j = 0
.loop1_j:
    cmp rdx, r11
    jge .end_step1_j
    
    # Compute index for E[i*nj + j]
    mov rsi, rcx
    imul rsi, r11
    add rsi, rdx
    
    # Initialize accumulator for E[i][j]
    xorpd xmm0, xmm0
    
    xor r8, r8          # k = 0
.loop1_k:
    cmp r8, r12
    jge .end_step1_k
    
    # Load A[i*nk + k]
    mov r9, rcx
    imul r9, r12
    add r9, r8
    movsd xmm1, [rax + r9*8]
    
    # Load B[k*nj + j]
    mov r9, r8
    imul r9, r11
    add r9, rdx
    movsd xmm2, [rbx + r9*8]
    
    # Multiply and accumulate
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r8
    jmp .loop1_k
    
.end_step1_k:
    # Store E[i*nj + j]
    movsd [r15 + rsi*8], xmm0
    
    inc rdx
    jmp .loop1_j
    
.end_step1_j:
    inc rcx
    jmp .loop1_i
    
.end_step1:
    # Step 2: Compute F = C * D
    # F is nj x nl, C is nj x nm, D is nm x nl
    mov rax, [rbp+40]   # rax = C pointer
    mov rbx, [rbp+48]   # rbx = D pointer
    mov rcx, [rbp+32]   # rcx = F pointer
    
    xor rdx, rdx        # j = 0
.loop2_j:
    cmp rdx, r11
    jge .end_step2
    
    xor r9, r9          # l = 0
.loop2_l:
    cmp r9, r13
    jge .end_step2_l
    
    # Compute index for F[j*nl + l]
    mov rsi, rdx
    imul rsi, r13
    add rsi, r9
    
    # Initialize accumulator for F[j][l]
    xorpd xmm0, xmm0
    
    xor r8, r8          # m = 0
.loop2_m:
    cmp r8, r14
    jge .end_step2_m
    
    # Load C[j*nm + m]
    mov r10, rdx
    imul r10, r14
    add r10, r8
    movsd xmm1, [rax + r10*8]
    
    # Load D[m*nl + l]
    mov r10, r8
    imul r10, r13
    add r10, r9
    movsd xmm2, [rbx + r10*8]
    
    # Multiply and accumulate
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r8
    jmp .loop2_m
    
.end_step2_m:
    # Store F[j*nl + l]
    movsd [rcx + rsi*8], xmm0
    
    inc r9
    jmp .loop2_l
    
.end_step2_l:
    inc rdx
    jmp .loop2_j
    
.end_step2:
    # Step 3: Compute G = E * F
    # G is ni x nl, E is ni x nj, F is nj x nl
    mov rax, [rbp+56]   # rax = G pointer
    mov rbx, [rbp+32]   # rbx = F pointer
    
    xor rcx, rcx        # i = 0
.loop3_i:
    cmp rcx, r10
    jge .end_step3
    
    xor rdx, rdx        # l = 0
.loop3_l:
    cmp rdx, r13
    jge .end_step3_l
    
    # Compute index for G[i*nl + l]
    mov rsi, rcx
    imul rsi, r13
    add rsi, rdx
    
    # Initialize accumulator for G[i][l]
    xorpd xmm0, xmm0
    
    xor r8, r8          # j = 0
.loop3_j:
    cmp r8, r11
    jge .end_step3_j
    
    # Load E[i*nj + j]
    mov r9, rcx
    imul r9, r11
    add r9, r8
    movsd xmm1, [r15 + r9*8]
    
    # Load F[j*nl + l]
    mov r9, r8
    imul r9, r13
    add r9, rdx
    movsd xmm2, [rbx + r9*8]
    
    # Multiply and accumulate
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r8
    jmp .loop3_j
    
.end_step3_j:
    # Store G[i*nl + l]
    movsd [rax + rsi*8], xmm0
    
    inc rdx
    jmp .loop3_l
    
.end_step3_l:
    inc rcx
    jmp .loop3_i
    
.end_step3:
    # Restore registers and return
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
