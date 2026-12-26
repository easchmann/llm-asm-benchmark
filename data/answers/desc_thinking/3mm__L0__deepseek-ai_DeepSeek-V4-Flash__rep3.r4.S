.globl mm3
.text

mm3:
    push %rbp
    mov %rsp, %rbp
    sub $80, %rsp
    
    # Save arguments to stack
    mov %rdi, -8(%rbp)    # ni
    mov %rsi, -16(%rbp)   # nj
    mov %rdx, -24(%rbp)   # nk
    mov %rcx, -32(%rbp)   # nl
    mov %r8, -40(%rbp)    # nm
    mov %r9, -48(%rbp)    # E
    mov 16(%rbp), %rax
    mov %rax, -56(%rbp)   # A
    mov 24(%rbp), %rax
    mov %rax, -64(%rbp)   # B
    mov 32(%rbp), %rax
    mov %rax, -72(%rbp)   # F
    mov 40(%rbp), %rax
    mov %rax, -80(%rbp)   # C
    # D and G we'll access directly from stack

    # === Compute E = A * B  (ni x nj) ===
    mov -8(%rbp), %rax
    test %rax, %rax
    jz .L_end_E
    xor %r8, %r8          # i = 0
.L_loop_i_E:
    cmp %rax, %r8
    jge .L_end_E
    xor %r9, %r9          # j = 0
.L_loop_j_E:
    mov -16(%rbp), %rcx
    cmp %rcx, %r9
    jge .L_next_i_E
    
    # E[i*nj + j] = 0
    mov %r8, %rax
    imul %rcx, %rax
    add %r9, %rax
    mov -48(%rbp), %rdx   # E
    xorps %xmm0, %xmm0
    movsd %xmm0, (%rdx,%rax,8)
    
    xor %r10, %r10        # k = 0
.L_loop_k_E:
    mov -24(%rbp), %rcx   # nk
    cmp %rcx, %r10
    jge .L_next_j_E
    
    # A[i*nk + k]
    mov %r8, %rax
    imul %rcx, %rax
    add %r10, %rax
    mov -56(%rbp), %rdx   # A
    movsd (%rdx,%rax,8), %xmm1
    
    # B[k*nj + j]
    mov %r10, %rax
    imul -16(%rbp), %rax
    add %r9, %rax
    mov -64(%rbp), %rdx   # B
    mulsd (%rdx,%rax,8), %xmm1
    
    # E[i*nj + j] += ...
    mov %r8, %rax
    imul -16(%rbp), %rax
    add %r9, %rax
    mov -48(%rbp), %rdx
    addsd (%rdx,%rax,8), %xmm1
    movsd %xmm1, (%rdx,%rax,8)
    
    inc %r10
    jmp .L_loop_k_E
.L_next_j_E:
    inc %r9
    jmp .L_loop_j_E
.L_next_i_E:
    inc %r8
    jmp .L_loop_i_E
.L_end_E:

    # === Compute F = C * D  (nj x nl) ===
    mov -16(%rbp), %rax
    test %rax, %rax
    jz .L_end_F
    xor %r8, %r8          # i = 0
.L_loop_i_F:
    cmp %rax, %r8
    jge .L_end_F
    xor %r9, %r9          # j = 0
.L_loop_j_F:
    mov -32(%rbp), %rcx
    cmp %rcx, %r9
    jge .L_next_i_F
    
    # F[i*nl + j] = 0
    mov %r8, %rax
    imul %rcx, %rax
    add %r9, %rax
    mov -72(%rbp), %rdx   # F
    xorps %xmm0, %xmm0
    movsd %xmm0, (%rdx,%rax,8)
    
    xor %r10, %r10        # k = 0
.L_loop_k_F:
    mov -40(%rbp), %rcx   # nm
    cmp %rcx, %r10
    jge .L_next_j_F
    
    # C[i*nm + k]
    mov %r8, %rax
    imul %rcx, %rax
    add %r10, %rax
    mov -80(%rbp), %rdx   # C
    movsd (%rdx,%rax,8), %xmm1
    
    # D[k*nl + j]
    mov %r10, %rax
    imul -32(%rbp), %rax
    add %r9, %rax
    mov 48(%rbp), %rdx    # D
    mulsd (%rdx,%rax,8), %xmm1
    
    # F[i*nl + j] += ...
    mov %r8, %rax
    imul -32(%rbp), %rax
    add %r9, %rax
    mov -72(%rbp), %rdx
    addsd (%rdx,%rax,8), %xmm1
    movsd %xmm1, (%rdx,%rax,8)
    
    inc %r10
    jmp .L_loop_k_F
.L_next_j_F:
    inc %r9
    jmp .L_loop_j_F
.L_next_i_F:
    inc %r8
    jmp .L_loop_i_F
.L_end_F:

    # === Compute G = E * F  (ni x nl) ===
    mov 56(%rbp), %rax    # G
    mov %rax, -80(%rbp)   # store G in -80 (reuse)
    mov -8(%rbp), %rax
    test %rax, %rax
    jz .L_end_G
    xor %r8, %r8          # i = 0
.L_loop_i_G:
    cmp %rax, %r8
    jge .L_end_G
    xor %r9, %r9          # j = 0
.L_loop_j_G:
    mov -32(%rbp), %rcx
    cmp %rcx, %r9
    jge .L_next_i_G
    
    # G[i*nl + j] = 0
    mov %r8, %rax
    imul %rcx, %rax
    add %r9, %rax
    mov -80(%rbp), %rdx   # G
    xorps %xmm0, %xmm0
    movsd %xmm0, (%rdx,%rax,8)
    
    xor %r10, %r10        # k = 0
.L_loop_k_G:
    mov -16(%rbp), %rcx   # nj
    cmp %rcx, %r10
    jge .L_next_j_G
    
    # E[i*nj + k]
    mov %r8, %rax
    imul %rcx, %rax
    add %r10, %rax
    mov -48(%rbp), %rdx   # E
    movsd (%rdx,%rax,8), %xmm1
    
    # F[k*nl + j]
    mov %r10, %rax
    imul -32(%rbp), %rax
    add %r9, %rax
    mov -72(%rbp), %rdx   # F
    mulsd (%rdx,%rax,8), %xmm1
    
    # G[i*nl + j] += ...
    mov %r8, %rax
    imul -32(%rbp), %rax
    add %r9, %rax
    mov -80(%rbp), %rdx
    addsd (%rdx,%rax,8), %xmm1
    movsd %xmm1, (%rdx,%rax,8)
    
    inc %r10
    jmp .L_loop_k_G
.L_next_j_G:
    inc %r9
    jmp .L_loop_j_G
.L_next_i_G:
    inc %r8
    jmp .L_loop_i_G
.L_end_G:

    add $80, %rsp
    pop %rbp
    ret
.size mm3, .-mm3
