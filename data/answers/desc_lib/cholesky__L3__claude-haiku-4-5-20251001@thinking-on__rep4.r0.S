.globl cholesky
cholesky:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # rdi = n, rsi = A
    # r8 = k, r9 = j, r10 = i
    # r11 = index of A[k,k], r12 = index of A[i,k]
    
    xor %r8, %r8                    # k = 0
    
loop_k:
    cmp %rdi, %r8                   # if k >= n, done
    jge return_zero
    
    # Calculate A[k,k] index: k*n + k
    mov %r8, %rax
    imul %rdi, %rax
    add %r8, %rax
    mov %rax, %r11
    
    # Compute sum of A[k,j]^2 for j = 0..k-1
    xorpd %xmm0, %xmm0
    xor %r9, %r9
    
sum_loop_diag:
    cmp %r8, %r9
    jge sum_done_diag
    
    # Index of A[k,j]: k*n + j
    mov %r8, %rax
    imul %rdi, %rax
    add %r9, %rax
    
    movsd (%rsi, %rax, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r9
    jmp sum_loop_diag
    
sum_done_diag:
    # A[k,k] -= sum
    movsd (%rsi, %r11, 8), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, (%rsi, %r11, 8)
    
    # Check if A[k,k] > 0
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm1
    jbe return_k_plus_1
    
    # A[k,k] = sqrt(A[k,k])
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, (%rsi, %r11, 8)
    
    # Loop over i = k+1 to n-1
    mov %r8, %r10
    inc %r10
    
loop_i:
    cmp %rdi, %r10
    jge i_done
    
    # Index of A[i,k]: i*n + k
    mov %r10, %r12
    imul %rdi, %r12
    add %r8, %r12
    
    # Compute sum of A[i,j]*A[k,j] for j = 0..k-1
    xorpd %xmm0, %xmm0
    xor %r9, %r9
    
sum_loop_i:
    cmp %r8, %r9
    jge sum_done_i
    
    # Index of A[i,j]: i*n + j
    mov %r10, %rax
    imul %rdi, %rax
    add %r9, %rax
    
    movsd (%rsi, %rax, 8), %xmm1
    
    # Index of A[k,j]: k*n + j
    mov %r8, %rax
    imul %rdi, %rax
    add %r9, %rax
    
    movsd (%rsi, %rax, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r9
    jmp sum_loop_i
    
sum_done_i:
    # A[i,k] -= sum
    movsd (%rsi, %r12, 8), %xmm1
    subsd %xmm0, %xmm1
    
    # A[i,k] /= A[k,k]
    movsd (%rsi, %r11, 8), %xmm2
    divsd %xmm2, %xmm1
    
    movsd %xmm1, (%rsi, %r12, 8)
    
    inc %r10
    jmp loop_i
    
i_done:
    inc %r8
    jmp loop_k
    
return_zero:
    xor %rax, %rax
    jmp cleanup
    
return_k_plus_1:
    mov %r8, %rax
    inc %rax
    
cleanup:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
