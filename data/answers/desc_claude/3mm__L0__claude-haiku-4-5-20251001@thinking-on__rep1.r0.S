.globl mm3
mm3:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Arguments in registers:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # Stack arguments [relative to rbp]:
    # rbp+16 = A, rbp+24 = B, rbp+32 = F, rbp+40 = C, rbp+48 = D, rbp+56 = G
    
    # Load stack arguments into registers
    mov r12, [rbp + 16]   # r12 = A
    mov r13, [rbp + 24]   # r13 = B
    mov r14, [rbp + 32]   # r14 = F
    mov r15, [rbp + 40]   # r15 = C
    
    # ========== Part 1: E = A * B ==========
    # E[i*nj + j] = sum_k A[i*nk + k] * B[k*nj + j]
    xor rbx, rbx          # rbx = i
.loop1_i:
    cmp rbx, rdi          # i < ni?
    jge .done1_i
    
    xor r10, r10          # r10 = j
.loop1_j:
    cmp r10, rsi          # j < nj?
    jge .done1_j
    
    xorpd xmm0, xmm0      # sum = 0.0
    xor r11, r11          # r11 = k
.loop1_k:
    cmp r11, rdx          # k < nk?
    jge .done1_k
    
    # Load A[i*nk + k]
    mov rax, rbx
    imul rax, rdx
    add rax, r11
    movsd xmm1, [r12 + rax*8]
    
    # Load B[k*nj + j]
    mov rax, r11
    imul rax, rsi
    add rax, r10
    movsd xmm2, [r13 + rax*8]
    
    # Accumulate
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r11
    jmp .loop1_k
.done1_k:
    
    # Store E[i*nj + j]
    mov rax, rbx
    imul rax, rsi
    add rax, r10
    movsd [r9 + rax*8], xmm0
    
    inc r10
    jmp .loop1_j
.done1_j:
    
    inc rbx
    jmp .loop1_i
.done1_i:
    
    # ========== Part 2: F = C * D ==========
    # F[i*nl + j] = sum_k C[i*nm + k] * D[k*nl + j]
    mov rax, [rbp + 48]   # rax = D
    
    xor rbx, rbx          # rbx = i
.loop2_i:
    cmp rbx, rsi          # i < nj?
    jge .done2_i
    
    xor r10, r10          # r10 = j
.loop2_j:
    cmp r10, rcx          # j < nl?
    jge .done2_j
    
    xorpd xmm0, xmm0      # sum = 0.0
    xor r11, r11          # r11 = k
.loop2_k:
    cmp r11, r8           # k < nm?
    jge .done2_k
    
    # Load C[i*nm + k]
    mov rdx, rbx
    imul rdx, r8
    add rdx, r11
    movsd xmm1, [r15 + rdx*8]
    
    # Load D[k*nl + j]
    mov rdx, r11
    imul rdx, rcx
    add rdx, r10
    movsd xmm2, [rax + rdx*8]
    
    # Accumulate
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r11
    jmp .loop2_k
.done2_k:
    
    # Store F[i*nl + j]
    mov rdx, rbx
    imul rdx, rcx
    add rdx, r10
    movsd [r14 + rdx*8], xmm0
    
    inc r10
    jmp .loop2_j
.done2_j:
    
    inc rbx
    jmp .loop2_i
.done2_i:
    
    # ========== Part 3: G = E * F ==========
    # G[i*nl + j] = sum_k E[i*nj + k] * F[k*nl + j]
    mov rax, [rbp + 56]   # rax = G
    
    xor rbx, rbx          # rbx = i
.loop3_i:
    cmp rbx, rdi          # i < ni?
    jge .done3_i
    
    xor r10, r10          # r10 = j
.loop3_j:
    cmp r10, rcx          # j < nl?
    jge .done3_j
    
    xorpd xmm0, xmm0      # sum = 0.0
    xor r11, r11          # r11 = k
.loop3_k:
    cmp r11, rsi          # k < nj?
    jge .done3_k
    
    # Load E[i*nj + k]
    mov rdx, rbx
    imul rdx, rsi
    add rdx, r11
    movsd xmm1, [r9 + rdx*8]
    
    # Load F[k*nl + j]
    mov rdx, r11
    imul rdx, rcx
    add rdx, r10
    movsd xmm2, [r14 + rdx*8]
    
    # Accumulate
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r11
    jmp .loop3_k
.done3_k:
    
    # Store G[i*nl + j]
    mov rdx, rbx
    imul rdx, rcx
    add rdx, r10
    movsd [rax + rdx*8], xmm0
    
    inc r10
    jmp .loop3_j
.done3_j:
    
    inc rbx
    jmp .loop3_i
.done3_i:
    
    # Return
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
