.globl mm3
.align 16
mm3:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # [rbp+16] = A, [rbp+24] = B, [rbp+32] = F, [rbp+40] = C, [rbp+48] = D, [rbp+56] = G
    
    mov r12, r9              # r12 = E
    mov r13, [rbp + 16]      # r13 = A
    mov r14, [rbp + 24]      # r14 = B
    mov r15, [rbp + 32]      # r15 = F
    mov rbx, [rbp + 40]      # rbx = C
    mov r10, [rbp + 48]      # r10 = D
    mov r11, [rbp + 56]      # r11 = G
    
    # Save parameters on stack
    sub rsp, 48
    mov qword [rsp], rdi     # [rsp] = ni
    mov qword [rsp + 8], rsi # [rsp+8] = nj
    mov qword [rsp + 16], rdx # [rsp+16] = nk
    mov qword [rsp + 24], rcx # [rsp+24] = nl
    mov qword [rsp + 32], r8  # [rsp+32] = nm
    
    # Phase 1: E = A * B
    xor r8, r8               # i = 0
.phase1_i_loop:
    cmp r8, [rsp]            # i < ni?
    jge .phase1_done
    xor r9, r9               # j = 0
.phase1_j_loop:
    cmp r9, [rsp + 8]        # j < nj?
    jge .phase1_j_done
    
    vxorpd xmm0, xmm0, xmm0  # sum = 0
    xor rax, rax             # k = 0
.phase1_k_loop:
    cmp rax, [rsp + 16]      # k < nk?
    jge .phase1_k_done
    
    # E[i*nj + j] += A[i*nk + k] * B[k*nj + j]
    mov rcx, r8
    imul rcx, [rsp + 16]     # rcx = i*nk
    add rcx, rax             # rcx = i*nk + k
    vmovsd xmm1, [r13 + rcx*8] # xmm1 = A[i*nk + k]
    
    mov rcx, rax
    imul rcx, [rsp + 8]      # rcx = k*nj
    add rcx, r9              # rcx = k*nj + j
    vmovsd xmm2, [r14 + rcx*8] # xmm2 = B[k*nj + j]
    
    vmulsd xmm1, xmm1, xmm2
    vaddsd xmm0, xmm0, xmm1
    
    inc rax
    jmp .phase1_k_loop
.phase1_k_done:
    
    mov rcx, r8
    imul rcx, [rsp + 8]      # rcx = i*nj
    add rcx, r9              # rcx = i*nj + j
    vmovsd [r12 + rcx*8], xmm0 # E[i*nj + j] = sum
    
    inc r9
    jmp .phase1_j_loop
.phase1_j_done:
    inc r8
    jmp .phase1_i_loop
.phase1_done:
    
    # Phase 2: F = C * D
    xor r8, r8               # i = 0
.phase2_i_loop:
    cmp r8, [rsp + 8]        # i < nj?
    jge .phase2_done
    xor r9, r9               # j = 0
.phase2_j_loop:
    cmp r9, [rsp + 24]       # j < nl?
    jge .phase2_j_done
    
    vxorpd xmm0, xmm0, xmm0  # sum = 0
    xor rax, rax             # k = 0
.phase2_k_loop:
    cmp rax, [rsp + 32]      # k < nm?
    jge .phase2_k_done
    
    # F[i*nl + j] += C[i*nm + k] * D[k*nl + j]
    mov rcx, r8
    imul rcx, [rsp + 32]     # rcx = i*nm
    add rcx, rax             # rcx = i*nm + k
    vmovsd xmm1, [rbx + rcx*8] # xmm1 = C[i*nm + k]
    
    mov rcx, rax
    imul rcx, [rsp + 24]     # rcx = k*nl
    add rcx, r9              # rcx = k*nl + j
    vmovsd xmm2, [r10 + rcx*8] # xmm2 = D[k*nl + j]
    
    vmulsd xmm1, xmm1, xmm2
    vaddsd xmm0, xmm0, xmm1
    
    inc rax
    jmp .phase2_k_loop
.phase2_k_done:
    
    mov rcx, r8
    imul rcx, [rsp + 24]     # rcx = i*nl
    add rcx, r9              # rcx = i*nl + j
    vmovsd [r15 + rcx*8], xmm0 # F[i*nl + j] = sum
    
    inc r9
    jmp .phase2_j_loop
.phase2_j_done:
    inc r8
    jmp .phase2_i_loop
.phase2_done:
    
    # Phase 3: G = E * F
    xor r8, r8               # i = 0
.phase3_i_loop:
    cmp r8, [rsp]            # i < ni?
    jge .phase3_done
    xor r9, r9               # j = 0
.phase3_j_loop:
    cmp r9, [rsp + 24]       # j < nl?
    jge .phase3_j_done
    
    vxorpd xmm0, xmm0, xmm0  # sum = 0
    xor rax, rax             # k = 0
.phase3_k_loop:
    cmp rax, [rsp + 8]       # k < nj?
    jge .phase3_k_done
    
    # G[i*nl + j] += E[i*nj + k] * F[k*nl + j]
    mov rcx, r8
    imul rcx, [rsp + 8]      # rcx = i*nj
    add rcx, rax             # rcx = i*nj + k
    vmovsd xmm1, [r12 + rcx*8] # xmm1 = E[i*nj + k]
    
    mov rcx, rax
    imul rcx, [rsp + 24]     # rcx = k*nl
    add rcx, r9              # rcx = k*nl + j
    vmovsd xmm2, [r15 + rcx*8] # xmm2 = F[k*nl + j]
    
    vmulsd xmm1, xmm1, xmm2
    vaddsd xmm0, xmm0, xmm1
    
    inc rax
    jmp .phase3_k_loop
.phase3_k_done:
    
    mov rcx, r8
    imul rcx, [rsp + 24]     # rcx = i*nl
    add rcx, r9              # rcx = i*nl + j
    vmovsd [r11 + rcx*8], xmm0 # G[i*nl + j] = sum
    
    inc r9
    jmp .phase3_j_loop
.phase3_j_done:
    inc r8
    jmp .phase3_i_loop
.phase3_done:
    
    add rsp, 48
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
