.globl syrk
.text
.align 16
syrk:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = m
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = C (pointer)
    # rcx = A (pointer)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp          # Allocate 16 bytes for local storage (alpha, padding)
    
    # Save parameters
    mov %rdi, %r12        # r12 = n
    mov %rsi, %r13        # r13 = m
    movsd %xmm0, -8(%rbp) # Save alpha on stack at -8(%rbp)
    movsd %xmm1, %xmm2    # xmm2 = beta
    mov %rdx, %r14        # r14 = C
    mov %rcx, %r15        # r15 = A
    
    # Main loop over rows i
    xor %r8, %r8          # r8 = i
    
.L_i_loop:
    cmp %r8, %r12
    jle .L_done
    
    # Step 1: Multiply row i of C by beta
    # for (long j = 0; j <= i; j++)
    #     C[i * n + j] *= beta
    
    mov %r8, %rax
    imul %r12, %rax       # rax = i * n
    lea (%r14, %rax, 8), %rbx  # rbx = &C[i*n]
    
    xor %r9, %r9          # r9 = j
    
.L_beta_loop:
    cmp %r8, %r9
    jg .L_beta_done
    
    movsd (%rbx, %r9, 8), %xmm3
    mulsd %xmm2, %xmm3
    movsd %xmm3, (%rbx, %r9, 8)
    
    inc %r9
    jmp .L_beta_loop
    
.L_beta_done:
    
    # Step 2: Add alpha * A[i*m + k] * A[j*m + k] for all k, j <= i
    # for (long k = 0; k < m; k++)
    #     for (long j = 0; j <= i; j++)
    #         C[i * n + j] += alpha * A[i * m + k] * A[j * m + k]
    
    xor %r10, %r10        # r10 = k
    
.L_k_loop:
    cmp %r10, %r13
    jle .L_k_done
    
    # Compute A[i * m + k]
    mov %r8, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r15, %rax, 8), %xmm3  # xmm3 = A[i*m + k]
    
    # Inner loop over j
    xor %r9, %r9          # r9 = j
    
.L_j_loop:
    cmp %r8, %r9
    jg .L_j_done
    
    # Compute A[j * m + k]
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r15, %rax, 8), %xmm4  # xmm4 = A[j*m + k]
    
    # Compute alpha * A[i*m + k] * A[j*m + k]
    movsd -8(%rbp), %xmm5         # xmm5 = alpha
    mulsd %xmm3, %xmm4            # xmm4 = A[i*m+k] * A[j*m+k]
    mulsd %xmm5, %xmm4            # xmm4 = alpha * A[i*m+k] * A[j*m+k]
    
    # Add to C[i*n + j]
    mov %r8, %rax
    imul %r12, %rax
    add %r9, %rax
    movsd (%r14, %rax, 8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r14, %rax, 8)
    
    inc %r9
    jmp .L_j_loop
    
.L_j_done:
    inc %r10
    jmp .L_k_loop
    
.L_k_done:
    inc %r8
    jmp .L_i_loop
    
.L_done:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
