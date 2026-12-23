.globl mm3
.text

mm3:
    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp
    
    # Save all arguments to stack local slots
    mov %rdi, -8(%rbp)    # ni
    mov %rsi, -16(%rbp)   # nj
    mov %rdx, -24(%rbp)   # nk
    mov %rcx, -32(%rbp)   # nl
    mov %r8, -40(%rbp)    # nm
    mov %r9, -48(%rbp)    # E
    mov 16(%rbp), %rax    # A
    mov %rax, -56(%rbp)
    mov 24(%rbp), %rax    # B
    mov %rax, -64(%rbp)
    # F at 32(%rbp), C at 40(%rbp), D at 48(%rbp), G at 56(%rbp)
    # We'll load these as needed

    # Compute E = A * B  (ni x nj)
    mov -8(%rbp), %rax    # ni
    xor %r8d, %r8d        # i = 0 (use r8 as loop counter, caller-saved)
.L_loop_i_E:
    cmp %rax, %r8
    jge .L_end_E
    xor %r9d, %r9d        # j = 0 (use r9)
.L_loop_j_E:
    mov -16(%rbp), %rcx   # nj
    cmp %rcx, %r9
    jge .L_next_i_E
    
    # Compute index = i*nj + j
    mov %r8, %rax
    imul %rcx, %rax
    add %r9, %rax         # rax = i*nj + j
    mov -48(%rbp), %rdx   # E
    movsd (%rdx,%rax,8), %xmm1  # load current E[i][j]
    xorps %xmm0, %xmm0
    movsd %xmm0, (%rdx,%rax,8)   # E[i][j] = 0
    
    xor %r10d, %r10d      # k = 0 (use r10)
.L_loop_k_E:
    mov -24(%rbp), %rcx   # nk
    cmp %rcx, %r10
    jge .L_next_j_E
    
    # A[i][k] = A[i*nk + k]
    mov %r8, %rax
    imul %rcx, %rax       # i*nk
    add %r10, %rax        # + k
    mov -56(%rbp), %rdx   # A
    movsd (%rdx,%rax,8), %xmm2
    
    # B[k][j] = B[k*nj + j]
    mov %r10, %rax
    imul -16(%rbp), %rax  # k*nj
    add %r9, %rax         # + j
    mov -64(%rbp), %rdx   # B
    movsd (%rdx,%rax,8), %xmm3
    
    mulsd %xmm3, %xmm2    # A[i][k] * B[k][j]
    mov -48(%rbp), %rdx   # E
    mov %r8, %rax
    imul -16(%rbp), %rax
    add %r9, %rax
    movsd (%rdx,%rax,8), %xmm4
    addsd %xmm2, %xmm4
    movsd %xmm4, (%rdx,%rax,8)
    
    inc %r10
    jmp .L_loop_k_E
.L_next_j_E:
    inc %r9
    jmp .L_loop_j_E
.L_next_i_E:
    inc %r8
    jmp .L_loop_i_E
.L_end_E:

    # Compute F = C * D  (nj x nl)
    mov -16(%rbp), %rax   # nj
    xor %r8d, %r8d        # i = 0
.L_loop_i_F:
    cmp %rax, %r8
    jge .L_end_F
    xor %r9d, %r9d        # j = 0
.L_loop_j_F:
    mov -32(%rbp), %rcx   # nl
    cmp %rcx, %r9
    jge .L_next_i_F
    
    # index = i*nl + j
    mov %r8, %rax
    imul %rcx, %rax
    add %r9, %rax
    mov 32(%rbp), %rdx    # F (stack slot)
    movsd (%rdx,%rax,8), %xmm1
    xorps %xmm0, %xmm0
    movsd %xmm0, (%rdx,%rax,8)
    
    xor %r10d, %r10d      # k = 0
.L_loop_k_F:
    mov -40(%rbp), %rcx   # nm
    cmp %rcx, %r10
    jge .L_next_j_F
    
    # C[i][k] = C[i*nm + k]
    mov %r8, %rax
    imul %rcx, %rax
    add %r10, %rax
    mov 40(%rbp), %rdx    # C
    movsd (%rdx,%rax,8), %xmm2
    
    # D[k][j] = D[k*nl + j]
    mov %r10, %rax
    imul -32(%rbp), %rax  # k*nl
    add %r9, %rax
    mov 48(%rbp), %rdx    # D
    movsd (%rdx,%rax,8), %xmm3
    
    mulsd %xmm3, %xmm2
    mov 32(%rbp), %rdx    # F
    mov %r8, %rax
    imul -32(%rbp), %rax
    add %r9, %rax
    movsd (%rdx,%rax,8), %xmm4
    addsd %xmm2, %xmm4
    movsd %xmm4, (%rdx,%rax,8)
    
    inc %r10
    jmp .L_loop_k_F
.L_next_j_F:
    inc %r9
    jmp .L_loop_j_F
.L_next_i_F:
    inc %r8
    jmp .L_loop_i_F
.L_end_F:

    # Compute G = E * F  (ni x nl)
    mov -8(%rbp), %rax    # ni
    xor %r8d, %r8d        # i = 0
.L_loop_i_G:
    cmp %rax, %r8
    jge .L_end_G
    xor %r9d, %r9d        # j = 0
.L_loop_j_G:
    mov -32(%rbp), %rcx   # nl
    cmp %rcx, %r9
    jge .L_next_i_G
    
    # index = i*nl + j
    mov %r8, %rax
    imul %rcx, %rax
    add %r9, %rax
    mov 56(%rbp), %rdx    # G
    movsd (%rdx,%rax,8), %xmm1
    xorps %xmm0, %xmm0
    movsd %xmm0, (%rdx,%rax,8)
    
    xor %r10d, %r10d      # k = 0
.L_loop_k_G:
    mov -16(%rbp), %rcx   # nj
    cmp %rcx, %r10
    jge .L_next_j_G
    
    # E[i][k] = E[i*nj + k]
    mov %r8, %rax
    imul %rcx, %rax
    add %r10, %rax
    mov -48(%rbp), %rdx   # E
    movsd (%rdx,%rax,8), %xmm2
    
    # F[k][j] = F[k*nl + j]
    mov %r10, %rax
    imul -32(%rbp), %rax  # k*nl
    add %r9, %rax
    mov 32(%rbp), %rdx    # F
    movsd (%rdx,%rax,8), %xmm3
    
    mulsd %xmm3, %xmm2
    mov 56(%rbp), %rdx    # G
    mov %r8, %rax
    imul -32(%rbp), %rax
    add %r9, %rax
    movsd (%rdx,%rax,8), %xmm4
    addsd %xmm2, %xmm4
    movsd %xmm4, (%rdx,%rax,8)
    
    inc %r10
    jmp .L_loop_k_G
.L_next_j_G:
    inc %r9
    jmp .L_loop_j_G
.L_next_i_G:
    inc %r8
    jmp .L_loop_i_G
.L_end_G:

    add $64, %rsp
    pop %rbp
    ret
.size mm3, .-mm3
