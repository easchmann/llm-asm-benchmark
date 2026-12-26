.globl mm3
mm3:
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # Stack arguments (after call): A at 16(%rbp), B at 24(%rbp), F at 32(%rbp), 
    # C at 40(%rbp), D at 48(%rbp), G at 56(%rbp)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save size parameters in callee-saved registers
    mov %rdi, %r12       # ni
    mov %rsi, %r13       # nj
    mov %rdx, %r14       # nk
    mov %rcx, %r15       # nl
    mov %r8, %rbx        # nm
    # r9 holds E pointer
    
    # === Compute E = A * B ===
    # E[i*nj+j] = sum_k A[i*nk+k] * B[k*nj+j]
    mov 16(%rbp), %r10   # A pointer
    mov 24(%rbp), %r11   # B pointer
    
    xor %rax, %rax       # i = 0
.e_loop_i:
    cmp %r12, %rax
    jge .e_end_i
    
    xor %rcx, %rcx       # j = 0
.e_loop_j:
    cmp %r13, %rcx
    jge .e_end_j
    
    pxor %xmm0, %xmm0    # sum = 0.0
    xor %rdx, %rdx       # k = 0
.e_loop_k:
    cmp %r14, %rdx
    jge .e_end_k
    
    # Load A[i][k] at index i*nk+k
    mov %rax, %rsi
    imul %r14, %rsi
    add %rdx, %rsi
    movsd (%r10, %rsi, 8), %xmm1
    
    # Load B[k][j] at index k*nj+j
    mov %rdx, %rsi
    imul %r13, %rsi
    add %rcx, %rsi
    movsd (%r11, %rsi, 8), %xmm2
    
    # Accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp .e_loop_k
    
.e_end_k:
    # Store E[i][j] at index i*nj+j
    mov %rax, %rsi
    imul %r13, %rsi
    add %rcx, %rsi
    movsd %xmm0, (%r9, %rsi, 8)
    
    inc %rcx
    jmp .e_loop_j
    
.e_end_j:
    inc %rax
    jmp .e_loop_i
    
.e_end_i:
    
    # === Compute F = C * D ===
    # F[i*nl+j] = sum_k C[i*nm+k] * D[k*nl+j]
    mov 32(%rbp), %r10   # F pointer
    mov 40(%rbp), %r11   # C pointer
    mov 48(%rbp), %r8    # D pointer
    
    xor %rax, %rax       # i = 0, iterate over nj rows
.f_loop_i:
    cmp %r13, %rax
    jge .f_end_i
    
    xor %rcx, %rcx       # j = 0, iterate over nl columns
.f_loop_j:
    cmp %r15, %rcx
    jge .f_end_j
    
    pxor %xmm0, %xmm0    # sum = 0.0
    xor %rdx, %rdx       # k = 0, iterate over nm
.f_loop_k:
    cmp %rbx, %rdx
    jge .f_end_k
    
    # Load C[i][k] at index i*nm+k
    mov %rax, %rsi
    imul %rbx, %rsi
    add %rdx, %rsi
    movsd (%r11, %rsi, 8), %xmm1
    
    # Load D[k][j] at index k*nl+j
    mov %rdx, %rsi
    imul %r15, %rsi
    add %rcx, %rsi
    movsd (%r8, %rsi, 8), %xmm2
    
    # Accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp .f_loop_k
    
.f_end_k:
    # Store F[i][j] at index i*nl+j
    mov %rax, %rsi
    imul %r15, %rsi
    add %rcx, %rsi
    movsd %xmm0, (%r10, %rsi, 8)
    
    inc %rcx
    jmp .f_loop_j
    
.f_end_j:
    inc %rax
    jmp .f_loop_i
    
.f_end_i:
    
    # === Compute G = E * F ===
    # G[i*nl+j] = sum_k E[i*nj+k] * F[k*nl+j]
    mov %r10, %r11       # F pointer (move from r10)
    mov 56(%rbp), %r10   # G pointer
    
    xor %rax, %rax       # i = 0, iterate over ni rows
.g_loop_i:
    cmp %r12, %rax
    jge .g_end_i
    
    xor %rcx, %rcx       # j = 0, iterate over nl columns
.g_loop_j:
    cmp %r15, %rcx
    jge .g_end_j
    
    pxor %xmm0, %xmm0    # sum = 0.0
    xor %rdx, %rdx       # k = 0, iterate over nj
.g_loop_k:
    cmp %r13, %rdx
    jge .g_end_k
    
    # Load E[i][k] at index i*nj+k
    mov %rax, %rsi
    imul %r13, %rsi
    add %rdx, %rsi
    movsd (%r9, %rsi, 8), %xmm1
    
    # Load F[k][j] at index k*nl+j
    mov %rdx, %rsi
    imul %r15, %rsi
    add %rcx, %rsi
    movsd (%r11, %rsi, 8), %xmm2
    
    # Accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp .g_loop_k
    
.g_end_k:
    # Store G[i][j] at index i*nl+j
    mov %rax, %rsi
    imul %r15, %rsi
    add %rcx, %rsi
    movsd %xmm0, (%r10, %rsi, 8)
    
    inc %rcx
    jmp .g_loop_j
    
.g_end_j:
    inc %rax
    jmp .g_loop_i
    
.g_end_i:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
