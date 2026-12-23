.globl mm2

mm2:
    # Arguments (System V AMD64 ABI):
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # xmm0 = alpha
    # xmm1 = beta
    # r8 = tmp
    # r9 = A
    # rax = B (passed on stack at [rsp+8])
    # r10 = C (passed on stack at [rsp+16])
    # r11 = D (passed on stack at [rsp+24])
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Save arguments
    mov r12, rdi        # ni
    mov r13, rsi        # nj
    mov r14, rdx        # nk
    mov r15, rcx        # nl
    
    # Load remaining arguments from stack
    mov rbx, [rsp + 56] # B
    mov r10, [rsp + 64] # C
    mov r11, [rsp + 72] # D
    
    # Store xmm0 (alpha) and xmm1 (beta) to stack for later use
    sub rsp, 32
    movsd [rsp], xmm0   # alpha
    movsd [rsp + 8], xmm1  # beta
    
    # First loop: compute tmp = alpha * A * B
    xor r3, r3          # i = 0
    
.loop_i1:
    cmp r3, r12
    jge .done_tmp
    
    xor r4, r4          # j = 0
    
.loop_j1:
    cmp r4, r13
    jge .next_i1
    
    # tmp[i * nj + j] = 0.0
    mov rax, r3
    imul rax, r13
    add rax, r4
    movsd qword ptr [r8 + rax*8], xmm2  # xmm2 should be 0.0
    xorpd xmm2, xmm2
    movsd qword ptr [r8 + rax*8], xmm2
    
    xor r5, r5          # k = 0
    
.loop_k1:
    cmp r5, r14
    jge .next_j1
    
    # tmp[i*nj + j] += alpha * A[i*nk + k] * B[k*nj + j]
    mov rax, r3
    imul rax, r14
    add rax, r5
    movsd xmm3, [r9 + rax*8]  # A[i*nk + k]
    
    mov rax, r5
    imul rax, r13
    add rax, r4
    movsd xmm4, [rbx + rax*8]  # B[k*nj + j]
    
    mulsd xmm3, xmm4
    movsd xmm5, [rsp]  # alpha
    mulsd xmm3, xmm5
    
    mov rax, r3
    imul rax, r13
    add rax, r4
    addsd xmm3, [r8 + rax*8]
    movsd [r8 + rax*8], xmm3
    
    inc r5
    jmp .loop_k1
    
.next_j1:
    inc r4
    jmp .loop_j1
    
.next_i1:
    inc r3
    jmp .loop_i1
    
.done_tmp:
    # Second loop: D = beta*D + tmp*C
    xor r3, r3          # i = 0
    
.loop_i2:
    cmp r3, r12
    jge .done_all
    
    xor r4, r4          # j = 0
    
.loop_j2:
    cmp r4, r15
    jge .next_i2
    
    # D[i*nl + j] *= beta
    mov rax, r3
    imul rax, r15
    add rax, r4
    movsd xmm3, [r11 + rax*8]  # D[i*nl + j]
    movsd xmm5, [rsp + 8]       # beta
    mulsd xmm3, xmm5
    
    # Add tmp[i*nj + k] * C[k*nl + j] for k=0..nj-1
    xor r5, r5          # k = 0
    
.loop_k2:
    cmp r5, r13
    jge .finish_j2
    
    mov rax, r3
    imul rax, r13
    add rax, r5
    movsd xmm6, [r8 + rax*8]   # tmp[i*nj + k]
    
    mov rax, r5
    imul rax, r15
    add rax, r4
    movsd xmm7, [r10 + rax*8]  # C[k*nl + j]
    
    mulsd xmm6, xmm7
    addsd xmm3, xmm6
    
    inc r5
    jmp .loop_k2
    
.finish_j2:
    mov rax, r3
    imul rax, r15
    add rax, r4
    movsd [r11 + rax*8], xmm3
    
    inc r4
    jmp .loop_j2
    
.next_i2:
    inc r3
    jmp .loop_i2
    
.done_all:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
