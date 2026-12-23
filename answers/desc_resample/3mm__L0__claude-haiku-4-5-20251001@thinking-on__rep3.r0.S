.section .text
.globl mm3

mm3:
    # Save registers and allocate local space
    pushq %rbp
    movq %rsp, %rbp
    subq $24, %rsp              # Space for 3 pointers (A, B, F)
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save additional argument pointers in local space
    movq 16(%rbp), %rax         # A pointer
    movq %rax, -8(%rbp)
    movq 24(%rbp), %rax         # B pointer
    movq %rax, -16(%rbp)
    movq 32(%rbp), %rax         # F pointer
    movq %rax, -24(%rbp)
    
    # Save remaining argument pointers in registers
    movq 40(%rbp), %r12         # C pointer
    movq 48(%rbp), %r13         # D pointer
    movq 56(%rbp), %r14         # G pointer
    # r9 already contains E pointer
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
    
    # ======= COMPUTE E = A * B =======
    xorq %r10, %r10             # i = 0
loop_e_i:
    cmpq %rdi, %r10
    jge end_e_i
    
    xorq %r11, %r11             # j = 0
loop_e_j:
    cmpq %rsi, %r11
    jge end_e_j
    
    pxor %xmm0, %xmm0           # E[i*nj+j] = 0.0
    
    xorq %rbx, %rbx             # k = 0
loop_e_k:
    cmpq %rdx, %rbx
    jge end_e_k
    
    # Load A[i*nk+k]
    movq %r10, %rax
    imulq %rdx, %rax
    addq %rbx, %rax
    movq -8(%rbp), %r15
    movsd (%r15, %rax, 8), %xmm1
    
    # Load B[k*nj+j]
    movq %rbx, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    movq -16(%rbp), %r15
    movsd (%r15, %rax, 8), %xmm2
    
    # E[i*nj+j] += A[i*nk+k] * B[k*nj+j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %rbx
    jmp loop_e_k
    
end_e_k:
    movq %r10, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    movsd %xmm0, (%r9, %rax, 8)
    
    incq %r11
    jmp loop_e_j
    
end_e_j:
    incq %r10
    jmp loop_e_i
    
end_e_i:
    
    # ======= COMPUTE F = C * D =======
    xorq %r10, %r10             # i = 0
loop_f_i:
    cmpq %rsi, %r10             # compare i with nj
    jge end_f_i
    
    xorq %r11, %r11             # j = 0
loop_f_j:
    cmpq %rcx, %r11             # compare j with nl
    jge end_f_j
    
    pxor %xmm0, %xmm0           # F[i*nl+j] = 0.0
    
    xorq %rbx, %rbx             # k = 0
loop_f_k:
    cmpq %r8, %rbx              # compare k with nm
    jge end_f_k
    
    # Load C[i*nm+k]
    movq %r10, %rax
    imulq %r8, %rax
    addq %rbx, %rax
    movsd (%r12, %rax, 8), %xmm1
    
    # Load D[k*nl+j]
    movq %rbx, %rax
    imulq %rcx, %rax
    addq %r11, %rax
    movsd (%r13, %rax, 8), %xmm2
    
    # F[i*nl+j] += C[i*nm+k] * D[k*nl+j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %rbx
    jmp loop_f_k
    
end_f_k:
    movq %r10, %rax
    imulq %rcx, %rax
    addq %r11, %rax
    movq -24(%rbp), %r15
    movsd %xmm0, (%r15, %rax, 8)
    
    incq %r11
    jmp loop_f_j
    
end_f_j:
    incq %r10
    jmp loop_f_i
    
end_f_i:
    
    # ======= COMPUTE G = E * F =======
    xorq %r10, %r10             # i = 0
loop_g_i:
    cmpq %rdi, %r10             # compare i with ni
    jge end_g_i
    
    xorq %r11, %r11             # j = 0
loop_g_j:
    cmpq %rcx, %r11             # compare j with nl
    jge end_g_j
    
    pxor %xmm0, %xmm0           # G[i*nl+j] = 0.0
    
    xorq %rbx, %rbx             # k = 0
loop_g_k:
    cmpq %rsi, %rbx             # compare k with nj
    jge end_g_k
    
    # Load E[i*nj+k]
    movq %r10, %rax
    imulq %rsi, %rax
    addq %rbx, %rax
    movsd (%r9, %rax, 8), %xmm1
    
    # Load F[k*nl+j]
    movq %rbx, %rax
    imulq %rcx, %rax
    addq %r11, %rax
    movq -24(%rbp), %r15
    movsd (%r15, %rax, 8), %xmm2
    
    # G[i*nl+j] += E[i*nj+k] * F[k*nl+j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %rbx
    jmp loop_g_k
    
end_g_k:
    movq %r10, %rax
    imulq %rcx, %rax
    addq %r11, %rax
    movsd %xmm0, (%r14, %rax, 8)
    
    incq %r11
    jmp loop_g_j
    
end_g_j:
    incq %r10
    jmp loop_g_i
    
end_g_i:
    
    # Restore registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    addq $24, %rsp
    popq %rbp
    retq
