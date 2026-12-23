.globl mm3

mm3:
    push %rbp
    mov %rsp, %rbp
    sub $8, %rsp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    // rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    // [rbp+16] = A, [rbp+24] = B, [rbp+32] = F
    // [rbp+40] = C, [rbp+48] = D, [rbp+56] = G
    
    // Save nl to stack
    mov %rcx, -8(%rbp)
    
    // ===== Step 1: E = A * B =====
    xor %rax, %rax      // i = 0
    
.loop_e_i:
    cmp %rdi, %rax
    jge .end_e
    
    xor %rbx, %rbx      // j = 0
    
.loop_e_j:
    cmp %rsi, %rbx
    jge .e_i_inc
    
    xorpd %xmm0, %xmm0  // sum = 0
    xor %r10, %r10      // k = 0
    
.loop_e_k:
    cmp %rdx, %r10
    jge .e_k_end
    
    // Load A[i*nk + k]
    mov 16(%rbp), %r11  // A pointer
    mov %rax, %r12
    imul %rdx, %r12
    add %r10, %r12
    movsd (%r11, %r12, 8), %xmm1
    
    // Load B[k*nj + j]
    mov 24(%rbp), %r11  // B pointer
    mov %r10, %r12
    imul %rsi, %r12
    add %rbx, %r12
    movsd (%r11, %r12, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r10
    jmp .loop_e_k
    
.e_k_end:
    // Store E[i*nj + j]
    mov %rax, %r10
    imul %rsi, %r10
    add %rbx, %r10
    movsd %xmm0, (%r9, %r10, 8)
    
    inc %rbx
    jmp .loop_e_j
    
.e_i_inc:
    inc %rax
    jmp .loop_e_i
    
.end_e:
    // ===== Step 2: F = C * D =====
    xor %rbx, %rbx      // j = 0
    
.loop_f_j:
    cmp %rsi, %rbx
    jge .end_f
    
    xor %rcx, %rcx      // l = 0
    
.loop_f_l:
    mov -8(%rbp), %r10  // Load nl
    cmp %r10, %rcx
    jge .f_j_inc
    
    xorpd %xmm0, %xmm0  // sum = 0
    xor %r11, %r11      // m = 0
    
.loop_f_m:
    cmp %r8, %r11
    jge .f_m_end
    
    // Load C[j*nm + m]
    mov 40(%rbp), %r12  // C pointer
    mov %rbx, %r13
    imul %r8, %r13
    add %r11, %r13
    movsd (%r12, %r13, 8), %xmm1
    
    // Load D[m*nl + l]
    mov 48(%rbp), %r12  // D pointer
    mov %r11, %r13
    imul %r10, %r13     // nl
    add %rcx, %r13
    movsd (%r12, %r13, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r11
    jmp .loop_f_m
    
.f_m_end:
    // Store F[j*nl + l]
    mov 32(%rbp), %r12  // F pointer
    mov %rbx, %r13
    imul %r10, %r13     // nl
    add %rcx, %r13
    movsd %xmm0, (%r12, %r13, 8)
    
    inc %rcx
    jmp .loop_f_l
    
.f_j_inc:
    inc %rbx
    jmp .loop_f_j
    
.end_f:
    // ===== Step 3: G = E * F =====
    xor %rax, %rax      // i = 0
    
.loop_g_i:
    cmp %rdi, %rax
    jge .end_g
    
    xor %rcx, %rcx      // l = 0
    
.loop_g_l:
    mov -8(%rbp), %r10  // Load nl
    cmp %r10, %rcx
    jge .g_i_inc
    
    xorpd %xmm0, %xmm0  // sum = 0
    xor %rbx, %rbx      // j = 0
    
.loop_g_j:
    cmp %rsi, %rbx
    jge .g_j_end
    
    // Load E[i*nj + j]
    mov %rax, %r11
    imul %rsi, %r11
    add %rbx, %r11
    movsd (%r9, %r11, 8), %xmm1
    
    // Load F[j*nl + l]
    mov 32(%rbp), %r12  // F pointer
    mov %rbx, %r13
    imul %r10, %r13     // nl
    add %rcx, %r13
    movsd (%r12, %r13, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rbx
    jmp .loop_g_j
    
.g_j_end:
    // Store G[i*nl + l]
    mov 56(%rbp), %r11  // G pointer
    mov %rax, %r12
    imul %r10, %r12     // nl
    add %rcx, %r12
    movsd %xmm0, (%r11, %r12, 8)
    
    inc %rcx
    jmp .loop_g_l
    
.g_i_inc:
    inc %rax
    jmp .loop_g_i
    
.end_g:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $8, %rsp
    pop %rbp
    ret
