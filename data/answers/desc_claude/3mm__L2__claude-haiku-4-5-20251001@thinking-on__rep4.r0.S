.globl mm3
mm3:
    push %rbp
    mov %rsp, %rbp
    
    sub $64, %rsp
    
    # Save arguments from registers and stack
    mov %rdi, 0(%rsp)        # ni
    mov %rsi, 8(%rsp)        # nj
    mov %rdx, 16(%rsp)       # nk
    mov %rcx, 24(%rsp)       # nl
    mov %r8, 32(%rsp)        # nm
    mov %r9, 40(%rsp)        # E
    mov 16(%rbp), %rax
    mov %rax, 48(%rsp)       # A
    mov 24(%rbp), %rax
    mov %rax, 56(%rsp)       # B
    
    # Compute E = A * B (ni x nj = ni x nk * nk x nj)
    mov 0(%rsp), %rdi        # ni
    mov 8(%rsp), %rsi        # nj
    mov 16(%rsp), %rdx       # nk
    mov 40(%rsp), %rcx       # E
    mov 48(%rsp), %r8        # A
    mov 56(%rsp), %r9        # B
    call matmul_ab
    
    # Load F, C, D, G from original stack
    mov 32(%rbp), %r10       # F
    mov 40(%rbp), %r11       # C
    mov 48(%rbp), %r12       # D
    mov 56(%rbp), %r13       # G
    
    # Compute F = C * D (nj x nl = nj x nm * nm x nl)
    mov 8(%rsp), %rdi        # nj
    mov 24(%rsp), %rsi       # nl
    mov 32(%rsp), %rdx       # nm
    mov %r10, %rcx           # F
    mov %r11, %r8            # C
    mov %r12, %r9            # D
    call matmul_ab
    
    # Compute G = E * F (ni x nl = ni x nj * nj x nl)
    mov 0(%rsp), %rdi        # ni
    mov 24(%rsp), %rsi       # nl
    mov 8(%rsp), %rdx        # nj
    mov %r13, %rcx           # G
    mov 40(%rsp), %r8        # E
    mov %r10, %r9            # F
    call matmul_ab
    
    add $64, %rsp
    mov %rbp, %rsp
    pop %rbp
    ret

matmul_ab:
    # Matrix multiply: C = A * B
    # rdi = m (rows of A and C)
    # rsi = n (cols of C and B)
    # rdx = k (cols of A, rows of B)
    # rcx = C (output pointer)
    # r8 = A (input pointer)
    # r9 = B (input pointer)
    
    push %rbx
    push %r12
    
    xor %r10d, %r10d         # i = 0
    
.L_i_loop:
    cmp %rdi, %r10
    jge .L_i_done
    
    xor %r11d, %r11d         # j = 0
    
.L_j_loop:
    cmp %rsi, %r11
    jge .L_j_done
    
    xorpd %xmm0, %xmm0       # sum = 0.0
    
    xor %r12d, %r12d         # p = 0
    
.L_p_loop:
    cmp %rdx, %r12
    jge .L_p_done
    
    # Compute index i*k + p for A
    mov %r10, %rax
    imul %rdx, %rax
    add %r12, %rax
    movsd (%r8, %rax, 8), %xmm1
    
    # Compute index p*n + j for B
    mov %r12, %rbx
    imul %rsi, %rbx
    add %r11, %rbx
    movsd (%r9, %rbx, 8), %xmm2
    
    # sum += A[i*k+p] * B[p*n+j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r12
    jmp .L_p_loop
    
.L_p_done:
    # Compute index i*n + j for C and store result
    mov %r10, %rax
    imul %rsi, %rax
    add %r11, %rax
    movsd %xmm0, (%rcx, %rax, 8)
    
    inc %r11
    jmp .L_j_loop
    
.L_j_done:
    inc %r10
    jmp .L_i_loop
    
.L_i_done:
    pop %r12
    pop %rbx
    ret
