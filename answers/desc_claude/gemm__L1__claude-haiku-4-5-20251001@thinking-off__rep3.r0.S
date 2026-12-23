.globl gemm
gemm:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B
    
    # Handle edge case: if ni <= 0, return
    test %rdi, %rdi
    jle .L_end
    
    # Save parameters
    mov %rdi, %r12    # r12 = ni
    mov %rsi, %r13    # r13 = nj
    mov %rdx, %r14    # r14 = nk
    movsd %xmm0, -8(%rbp)   # save alpha at [rbp-8]
    movsd %xmm1, -16(%rbp)  # save beta at [rbp-16]
    
    xor %r15, %r15    # r15 = i (row counter)
    
.L_row_loop:
    cmp %r15, %r12
    jle .L_end
    
    # For row i, first apply beta to all C[i][j]
    mov %r13, %rax    # rax = nj
    xor %rbx, %rbx    # rbx = j (column counter)
    
    movsd -16(%rbp), %xmm1  # reload beta
    
.L_beta_loop:
    cmp %rbx, %r13
    jle .L_beta_done
    
    # C[i*nj + j] *= beta
    mov %r15, %rax
    imul %r13, %rax
    add %rbx, %rax
    movsd (%rcx, %rax, 8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%rcx, %rax, 8)
    
    inc %rbx
    jmp .L_beta_loop
    
.L_beta_done:
    # Now process k loop for row i
    xor %r10, %r10    # r10 = k (depth counter)
    movsd -8(%rbp), %xmm0  # reload alpha
    
.L_k_loop:
    cmp %r10, %r14
    jle .L_k_done
    
    # A[i*nk + k]
    mov %r15, %rax
    imul %r14, %rax
    add %r10, %rax
    movsd (%r8, %rax, 8), %xmm2   # xmm2 = A[i][k]
    mulsd %xmm0, %xmm2             # xmm2 = alpha * A[i][k]
    
    # Process columns j with B[k][j]
    xor %rbx, %rbx    # rbx = j
    
.L_j_loop:
    cmp %rbx, %r13
    jle .L_j_done
    
    # B[k*nj + j]
    mov %r10, %rax
    imul %r13, %rax
    add %rbx, %rax
    movsd (%r9, %rax, 8), %xmm3   # xmm3 = B[k][j]
    
    # C[i*nj + j] += alpha*A[i][k]*B[k][j]
    mov %r15, %rax
    imul %r13, %rax
    add %rbx, %rax
    movsd (%rcx, %rax, 8), %xmm4
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, (%rcx, %rax, 8)
    
    inc %rbx
    jmp .L_j_loop
    
.L_j_done:
    inc %r10
    jmp .L_k_loop
    
.L_k_done:
    inc %r15
    jmp .L_row_loop
    
.L_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
