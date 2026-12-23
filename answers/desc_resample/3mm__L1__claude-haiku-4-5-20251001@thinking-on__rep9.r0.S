.globl mm3
mm3:
    push %rbp
    mov %rsp, %rbp
    sub $96, %rsp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save all arguments to local stack space for easy access
    mov %rdi, -8(%rbp)      # ni
    mov %rsi, -16(%rbp)     # nj
    mov %rdx, -24(%rbp)     # nk
    mov %rcx, -32(%rbp)     # nl
    mov %r8, -40(%rbp)      # nm
    mov %r9, -48(%rbp)      # E
    mov 16(%rbp), %rax
    mov %rax, -56(%rbp)     # A
    mov 24(%rbp), %rax
    mov %rax, -64(%rbp)     # B
    mov 32(%rbp), %rax
    mov %rax, -72(%rbp)     # F
    mov 40(%rbp), %rax
    mov %rax, -80(%rbp)     # C
    mov 48(%rbp), %rax
    mov %rax, -88(%rbp)     # D
    mov 56(%rbp), %rax
    mov %rax, -96(%rbp)     # G
    
    # Load frequently used dimension values into registers
    mov -8(%rbp), %r12      # r12 = ni
    mov -16(%rbp), %r13     # r13 = nj
    mov -24(%rbp), %r14     # r14 = nk
    mov -32(%rbp), %r15     # r15 = nl
    mov -40(%rbp), %rbx     # rbx = nm
    
    # ===== Compute E = A * B =====
    xor %r8, %r8            # i = 0
mm3_E_i:
    cmp %r12, %r8
    jge mm3_E_i_done
    
    xor %r10, %r10          # j = 0
mm3_E_j:
    cmp %r13, %r10
    jge mm3_E_j_done
    
    xorpd %xmm0, %xmm0      # sum = 0.0
    xor %r11, %r11          # k = 0
    
mm3_E_k:
    cmp %r14, %r11
    jge mm3_E_k_done
    
    # Load A[i*nk + k]
    mov %r8, %rax
    imul %r14, %rax
    add %r11, %rax
    mov -56(%rbp), %rcx     # rcx = A
    movsd (%rcx, %rax, 8), %xmm1
    
    # Load B[k*nj + j]
    mov -64(%rbp), %rcx     # rcx = B
    mov %r11, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%rcx, %rax, 8), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r11
    jmp mm3_E_k
    
mm3_E_k_done:
    # Store E[i*nj + j]
    mov %r8, %rax
    imul %r13, %rax
    add %r10, %rax
    mov -48(%rbp), %rcx     # rcx = E
    movsd %xmm0, (%rcx, %rax, 8)
    
    inc %r10
    jmp mm3_E_j
    
mm3_E_j_done:
    inc %r8
    jmp mm3_E_i
    
mm3_E_i_done:
    
    # ===== Compute F = C * D =====
    # F is nj x nl, C is nj x nm, D is nm x nl
    xor %r8, %r8            # i = 0
mm3_F_i:
    cmp %r13, %r8           # i < nj
    jge mm3_F_i_done
    
    xor %r10, %r10          # j = 0
mm3_F_j:
    cmp %r15, %r10          # j < nl
    jge mm3_F_j_done
    
    xorpd %xmm0, %xmm0      # sum = 0.0
    xor %r11, %r11          # k = 0
    
mm3_F_k:
    cmp %rbx, %r11          # k < nm
    jge mm3_F_k_done
    
    # Load C[i*nm + k]
    mov %r8, %rax
    imul %rbx, %rax
    add %r11, %rax
    mov -80(%rbp), %rcx     # rcx = C
    movsd (%rcx, %rax, 8), %xmm1
    
    # Load D[k*nl + j]
    mov -88(%rbp), %rcx     # rcx = D
    mov %r11, %rax
    imul %r15, %rax
    add %r10, %rax
    movsd (%rcx, %rax, 8), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r11
    jmp mm3_F_k
    
mm3_F_k_done:
    # Store F[i*nl + j]
    mov %r8, %rax
    imul %r15, %rax
    add %r10, %rax
    mov -72(%rbp), %rcx     # rcx = F
    movsd %xmm0, (%rcx, %rax, 8)
    
    inc %r10
    jmp mm3_F_j
    
mm3_F_j_done:
    inc %r8
    jmp mm3_F_i
    
mm3_F_i_done:
    
    # ===== Compute G = E * F =====
    # G is ni x nl, E is ni x nj, F is nj x nl
    xor %r8, %r8            # i = 0
mm3_G_i:
    cmp %r12, %r8           # i < ni
    jge mm3_G_i_done
    
    xor %r10, %r10          # j = 0
mm3_G_j:
    cmp %r15, %r10          # j < nl
    jge mm3_G_j_done
    
    xorpd %xmm0, %xmm0      # sum = 0.0
    xor %r11, %r11          # k = 0
    
mm3_G_k:
    cmp %r13, %r11          # k < nj
    jge mm3_G_k_done
    
    # Load E[i*nj + k]
    mov %r8, %rax
    imul %r13, %rax
    add %r11, %rax
    mov -48(%rbp), %rcx     # rcx = E
    movsd (%rcx, %rax, 8), %xmm1
    
    # Load F[k*nl + j]
    mov -72(%rbp), %rcx     # rcx = F
    mov %r11, %rax
    imul %r15, %rax
    add %r10, %rax
    movsd (%rcx, %rax, 8), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r11
    jmp mm3_G_k
    
mm3_G_k_done:
    # Store G[i*nl + j]
    mov %r8, %rax
    imul %r15, %rax
    add %r10, %rax
    mov -96(%rbp), %rcx     # rcx = G
    movsd %xmm0, (%rcx, %rax, 8)
    
    inc %r10
    jmp mm3_G_j
    
mm3_G_j_done:
    inc %r8
    jmp mm3_G_i
    
mm3_G_i_done:
    
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    leave
    ret
