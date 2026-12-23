.globl cholesky
cholesky:
    # Arguments: rdi = n, rsi = A
    # Returns: rax (0 on success, k+1 on failure)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12      # r12 = n
    mov %rsi, %r13      # r13 = A
    xor %r14, %r14      # r14 = k
    
.k_loop:
    cmp %r14, %r12
    jle .success
    
    # Compute L[k][k] = sqrt(A[k][k] - sum of L[k][j]^2 for j < k)
    mov %r14, %rax
    imul %r12, %rax     # rax = k * n
    add %r14, %rax      # rax = k * n + k
    lea (%r13, %rax, 8), %rbx  # rbx = &A[k][k]
    movsd (%rbx), %xmm0 # xmm0 = A[k][k]
    
    # Compute sum of L[k][j]^2 for j < k
    xorpd %xmm1, %xmm1
    test %r14, %r14
    jz .k_sum_done
    
    xor %r15, %r15      # r15 = j
.k_sum_loop:
    cmp %r14, %r15
    jge .k_sum_done
    
    mov %r14, %rax
    imul %r12, %rax     # rax = k * n + j
    add %r15, %rax
    movsd (%r13, %rax, 8), %xmm2  # xmm2 = L[k][j]
    mulsd %xmm2, %xmm2  # xmm2 = L[k][j]^2
    addsd %xmm2, %xmm1  # xmm1 += L[k][j]^2
    
    inc %r15
    jmp .k_sum_loop
    
.k_sum_done:
    subsd %xmm1, %xmm0  # xmm0 = A[k][k] - sum
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0 # Compare with 0
    jbe .not_pd
    
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, (%rbx)
    
    # Compute L[i][k] for i > k
    mov %r14, %r15
    inc %r15            # r15 = i = k + 1
    
.i_loop:
    cmp %r15, %r12
    jle .k_next
    
    # Compute L[i][k] = (A[i][k] - sum of L[i][j]*L[k][j] for j < k) / L[k][k]
    mov %r15, %rax
    imul %r12, %rax     # rax = i * n + k
    add %r14, %rax
    lea (%r13, %rax, 8), %r8   # r8 = &A[i][k]
    movsd (%r8), %xmm0  # xmm0 = A[i][k]
    
    # Compute sum of L[i][j]*L[k][j] for j < k
    xorpd %xmm1, %xmm1
    test %r14, %r14
    jz .i_sum_done
    
    xor %r9, %r9        # r9 = j
.i_sum_loop:
    cmp %r14, %r9
    jge .i_sum_done
    
    mov %r15, %rax
    imul %r12, %rax     # rax = i * n + j
    add %r9, %rax
    movsd (%r13, %rax, 8), %xmm2  # xmm2 = L[i][j]
    
    mov %r14, %rax
    imul %r12, %rax     # rax = k * n + j
    add %r9, %rax
    movsd (%r13, %rax, 8), %xmm3  # xmm3 = L[k][j]
    
    mulsd %xmm3, %xmm2  # xmm2 = L[i][j] * L[k][j]
    addsd %xmm2, %xmm1  # xmm1 += L[i][j] * L[k][j]
    
    inc %r9
    jmp .i_sum_loop
    
.i_sum_done:
    subsd %xmm1, %xmm0  # xmm0 = A[i][k] - sum
    movsd (%rbx), %xmm1 # xmm1 = L[k][k]
    divsd %xmm1, %xmm0  # xmm0 = (A[i][k] - sum) / L[k][k]
    movsd %xmm0, (%r8)  # Store L[i][k]
    
    inc %r15
    jmp .i_loop
    
.k_next:
    inc %r14
    jmp .k_loop
    
.not_pd:
    mov %r14, %rax
    inc %rax
    jmp .exit
    
.success:
    xor %rax, %rax
    
.exit:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
