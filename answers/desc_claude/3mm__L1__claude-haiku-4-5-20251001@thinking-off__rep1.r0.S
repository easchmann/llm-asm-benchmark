.globl mm3
.text

mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    # Arguments: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # Stack: [rsp+48]=A, [rsp+56]=B, [rsp+64]=F, [rsp+72]=C, [rsp+80]=D, [rsp+88]=G
    
    mov %rdi, %r14      # r14 = ni
    mov %rsi, %r15      # r15 = nj
    mov %rdx, %r12      # r12 = nk
    mov %rcx, %r13      # r13 = nl
    mov %r8, %rbx       # rbx = nm
    mov %r9, %r11       # r11 = E
    mov 48(%rbp), %r10  # r10 = A
    mov 56(%rbp), %r8   # r8 = B
    mov 64(%rbp), %r9   # r9 = F
    mov 72(%rbp), %rax  # rax = C
    mov 80(%rbp), %rcx  # rcx = D
    mov 88(%rbp), %rdx  # rdx = G
    
    # Save C, D, G on stack for later
    mov %rax, -8(%rbp)  # C at [rbp-8]
    mov %rcx, -16(%rbp) # D at [rbp-16]
    mov %rdx, -24(%rbp) # G at [rbp-24]
    
    # Compute E = A * B
    xor %rcx, %rcx      # i = 0
.loop_E_i:
    cmp %r14, %rcx
    jge .end_E
    
    xor %rdx, %rdx      # j = 0
.loop_E_j:
    cmp %r15, %rdx
    jge .next_E_i
    
    xorpd %xmm0, %xmm0  # sum = 0.0
    xor %rax, %rax      # k = 0
    
.loop_E_k:
    cmp %r12, %rax
    jge .store_E
    
    mov %rcx, %rsi
    imul %r12, %rsi
    add %rax, %rsi
    movsd (%r10, %rsi, 8), %xmm1   # A[i][k]
    
    mov %rax, %rsi
    imul %r15, %rsi
    add %rdx, %rsi
    movsd (%r8, %rsi, 8), %xmm2    # B[k][j]
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rax
    jmp .loop_E_k
    
.store_E:
    mov %rcx, %rsi
    imul %r15, %rsi
    add %rdx, %rsi
    movsd %xmm0, (%r11, %rsi, 8)   # E[i][j]
    
    inc %rdx
    jmp .loop_E_j
    
.next_E_i:
    inc %rcx
    jmp .loop_E_i
    
.end_E:
    # Compute F = C * D
    mov -8(%rbp), %r10  # C
    mov -16(%rbp), %r8  # D
    
    xor %rcx, %rcx      # i = 0
.loop_F_i:
    cmp %r15, %rcx
    jge .end_F
    
    xor %rdx, %rdx      # j = 0
.loop_F_j:
    cmp %r13, %rdx
    jge .next_F_i
    
    xorpd %xmm0, %xmm0  # sum = 0.0
    xor %rax, %rax      # k = 0
    
.loop_F_k:
    cmp %rbx, %rax
    jge .store_F
    
    mov %rcx, %rsi
    imul %rbx, %rsi
    add %rax, %rsi
    movsd (%r10, %rsi, 8), %xmm1   # C[i][k]
    
    mov %rax, %rsi
    imul %r13, %rsi
    add %rdx, %rsi
    movsd (%r8, %rsi, 8), %xmm2    # D[k][j]
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rax
    jmp .loop_F_k
    
.store_F:
    mov %rcx, %rsi
    imul %r13, %rsi
    add %rdx, %rsi
    movsd %xmm0, (%r9, %rsi, 8)    # F[i][j]
    
    inc %rdx
    jmp .loop_F_j
    
.next_F_i:
    inc %rcx
    jmp .loop_F_i
    
.end_F:
    # Compute G = E * F
    mov -24(%rbp), %r10 # G
    
    xor %rcx, %rcx      # i = 0
.loop_G_i:
    cmp %r14, %rcx
    jge .end_G
    
    xor %rdx, %rdx      # j = 0
.loop_G_j:
    cmp %r13, %rdx
    jge .next_G_i
    
    xorpd %xmm0, %xmm0  # sum = 0.0
    xor %rax, %rax      # k = 0
    
.loop_G_k:
    cmp %r15, %rax
    jge .store_G
    
    mov %rcx, %rsi
    imul %r15, %rsi
    add %rax, %rsi
    movsd (%r11, %rsi, 8), %xmm1   # E[i][k]
    
    mov %rax, %rsi
    imul %r13, %rsi
    add %rdx, %rsi
    movsd (%r9, %rsi, 8), %xmm2    # F[k][j]
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rax
    jmp .loop_G_k
    
.store_G:
    mov %rcx, %rsi
    imul %r13, %rsi
    add %rdx, %rsi
    movsd %xmm0, (%r10, %rsi, 8)   # G[i][j]
    
    inc %rdx
    jmp .loop_G_j
    
.next_G_i:
    inc %rcx
    jmp .loop_G_i
    
.end_G:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
