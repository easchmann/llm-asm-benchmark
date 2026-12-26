.globl gemm
gemm:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B
    # Compute: C = alpha * A * B + beta * C
    
    xor %r10, %r10      # i = 0
    
.L_i_loop:
    cmp %rdi, %r10
    jge .L_done
    
    xor %r11, %r11      # j = 0
    
.L_j_loop:
    cmp %rsi, %r11
    jge .L_i_next
    
    # Calculate C index: i * nj + j
    mov %r10, %rax
    imul %rsi, %rax
    add %r11, %rax
    
    # Load C[i][j] and multiply by beta
    movsd (%rcx,%rax,8), %xmm2
    mulsd %xmm1, %xmm2
    
    # Compute dot product of A[i][*] and B[*][j]
    xorpd %xmm3, %xmm3  # accumulator = 0.0
    
    xor %r12, %r12      # k = 0
    
.L_k_loop:
    cmp %rdx, %r12
    jge .L_k_done
    
    # Load A[i][k]
    mov %r10, %rbx
    imul %rdx, %rbx
    add %r12, %rbx
    movsd (%r8,%rbx,8), %xmm4
    
    # Load B[k][j]
    mov %r12, %r13
    imul %rsi, %r13
    add %r11, %r13
    movsd (%r9,%r13,8), %xmm5
    
    # Accumulate A[i][k] * B[k][j]
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    inc %r12
    jmp .L_k_loop
    
.L_k_done:
    # Multiply accumulator by alpha
    mulsd %xmm0, %xmm3
    
    # Add to beta*C[i][j]
    addsd %xmm3, %xmm2
    
    # Store result back to C[i][j]
    mov %r10, %rax
    imul %rsi, %rax
    add %r11, %rax
    movsd %xmm2, (%rcx,%rax,8)
    
    inc %r11
    jmp .L_j_loop
    
.L_i_next:
    inc %r10
    jmp .L_i_loop
    
.L_done:
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
