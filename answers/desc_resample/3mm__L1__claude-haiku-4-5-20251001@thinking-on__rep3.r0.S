.globl mm3
mm3:
    push %rbp
    mov %rsp, %rbp
    
    # Register arguments: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # Stack: 16(%rbp)=A, 24(%rbp)=B, 32(%rbp)=F, 40(%rbp)=C, 48(%rbp)=D, 56(%rbp)=G
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Allocate local variable space
    sub $96, %rsp
    
    # Save dimension arguments
    mov %rdi, 0(%rsp)   # ni
    mov %rsi, 8(%rsp)   # nj
    mov %rdx, 16(%rsp)  # nk
    mov %rcx, 24(%rsp)  # nl
    mov %r8, 32(%rsp)   # nm
    
    # Load pointer arguments
    mov 16(%rbp), %r10  # A
    mov 24(%rbp), %r11  # B
    mov 32(%rbp), %r12  # F
    mov 40(%rbp), %r13  # C
    mov 48(%rbp), %r14  # D
    mov 56(%rbp), %r15  # G
    
    # Save E pointer
    mov %r9, 40(%rsp)   # E
    
    # === Compute E = A * B ===
    xor %rax, %rax      # i = 0
loop_e_i:
    cmp 0(%rsp), %rax   # i < ni
    jge loop_e_i_end
    
    xor %rcx, %rcx      # j = 0
loop_e_j:
    cmp 8(%rsp), %rcx   # j < nj
    jge loop_e_j_end
    
    xorpd %xmm0, %xmm0  # accumulator = 0
    xor %rdx, %rdx      # k = 0
loop_e_k:
    cmp 16(%rsp), %rdx  # k < nk
    jge loop_e_k_end
    
    # A[i][k] = A + (i * nk + k) * 8
    mov %rax, %rbx
    mov 16(%rsp), %r8
    imul %r8, %rbx
    add %rdx, %rbx
    shl $3, %rbx
    movsd (%r10, %rbx), %xmm1
    
    # B[k][j] = B + (k * nj + j) * 8
    mov %rdx, %rbx
    mov 8(%rsp), %r8
    imul %r8, %rbx
    add %rcx, %rbx
    shl $3, %rbx
    movsd (%r11, %rbx), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp loop_e_k
loop_e_k_end:
    
    # E[i][j] = E + (i * nj + j) * 8
    mov %rax, %rbx
    mov 8(%rsp), %r8
    imul %r8, %rbx
    add %rcx, %rbx
    shl $3, %rbx
    mov 40(%rsp), %r9
    movsd %xmm0, (%r9, %rbx)
    
    inc %rcx
    jmp loop_e_j
loop_e_j_end:
    inc %rax
    jmp loop_e_i
loop_e_i_end:
    
    # === Compute F = C * D ===
    xor %rax, %rax      # i = 0 (row of F, nj rows)
loop_f_i:
    cmp 8(%rsp), %rax   # i < nj
    jge loop_f_i_end
    
    xor %rcx, %rcx      # j = 0 (col of F, nl cols)
loop_f_j:
    cmp 24(%rsp), %rcx  # j < nl
    jge loop_f_j_end
    
    xorpd %xmm0, %xmm0  # accumulator = 0
    xor %rdx, %rdx      # k = 0
loop_f_k:
    cmp 32(%rsp), %rdx  # k < nm
    jge loop_f_k_end
    
    # C[i][k] = C + (i * nm + k) * 8
    mov %rax, %rbx
    mov 32(%rsp), %r8
    imul %r8, %rbx
    add %rdx, %rbx
    shl $3, %rbx
    movsd (%r13, %rbx), %xmm1
    
    # D[k][j] = D + (k * nl + j) * 8
    mov %rdx, %rbx
    mov 24(%rsp), %r8
    imul %r8, %rbx
    add %rcx, %rbx
    shl $3, %rbx
    movsd (%r14, %rbx), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp loop_f_k
loop_f_k_end:
    
    # F[i][j] = F + (i * nl + j) * 8
    mov %rax, %rbx
    mov 24(%rsp), %r8
    imul %r8, %rbx
    add %rcx, %rbx
    shl $3, %rbx
    movsd %xmm0, (%r12, %rbx)
    
    inc %rcx
    jmp loop_f_j
loop_f_j_end:
    inc %rax
    jmp loop_f_i
loop_f_i_end:
    
    # === Compute G = E * F ===
    xor %rax, %rax      # i = 0 (row of G, ni rows)
loop_g_i:
    cmp 0(%rsp), %rax   # i < ni
    jge loop_g_i_end
    
    xor %rcx, %rcx      # j = 0 (col of G, nl cols)
loop_g_j:
    cmp 24(%rsp), %rcx  # j < nl
    jge loop_g_j_end
    
    xorpd %xmm0, %xmm0  # accumulator = 0
    xor %rdx, %rdx      # k = 0
loop_g_k:
    cmp 8(%rsp), %rdx   # k < nj
    jge loop_g_k_end
    
    # E[i][k] = E + (i * nj + k) * 8
    mov %rax, %rbx
    mov 8(%rsp), %r8
    imul %r8, %rbx
    add %rdx, %rbx
    shl $3, %rbx
    mov 40(%rsp), %r9
    movsd (%r9, %rbx), %xmm1
    
    # F[k][j] = F + (k * nl + j) * 8
    mov %rdx, %rbx
    mov 24(%rsp), %r8
    imul %r8, %rbx
    add %rcx, %rbx
    shl $3, %rbx
    movsd (%r12, %rbx), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp loop_g_k
loop_g_k_end:
    
    # G[i][j] = G + (i * nl + j) * 8
    mov %rax, %rbx
    mov 24(%rsp), %r8
    imul %r8, %rbx
    add %rcx, %rbx
    shl $3, %rbx
    movsd %xmm0, (%r15, %rbx)
    
    inc %rcx
    jmp loop_g_j
loop_g_j_end:
    inc %rax
    jmp loop_g_i
loop_g_i_end:
    
    # Restore registers and return
    add $96, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
