.globl cholesky

cholesky:
    # rdi = n
    # rsi = A (pointer to matrix)
    # Returns: 0 if successful, k+1 if not positive definite at step k
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = A
    xor %r14, %r14           # r14 = k (current step)
    
    # Handle n == 0
    test %r12, %r12
    jz .L_return_success
    
.L_main_loop:
    cmp %r14, %r12
    jle .L_return_success
    
    # Compute A[k][k] -= sum of L[k][j]^2 for j < k
    mov %r14, %rax
    imul %r12, %rax          # rax = k*n
    add %r14, %rax           # rax = k*n + k (index of A[k][k])
    lea (%r13,%rax,8), %rbx  # rbx = &A[k][k]
    
    movsd (%rbx), %xmm0      # xmm0 = A[k][k]
    
    # Sum L[k][j]^2 for j = 0 to k-1
    xor %r15, %r15           # r15 = j
    xorpd %xmm1, %xmm1      # xmm1 = sum
    
.L_sum_loop_k:
    cmp %r14, %r15
    jge .L_sum_done_k
    
    mov %r14, %rax
    imul %r12, %rax
    add %r15, %rax
    movsd (%r13,%rax,8), %xmm2  # xmm2 = L[k][j]
    mulsd %xmm2, %xmm2          # xmm2 = L[k][j]^2
    addsd %xmm2, %xmm1          # sum += L[k][j]^2
    
    inc %r15
    jmp .L_sum_loop_k
    
.L_sum_done_k:
    subsd %xmm1, %xmm0      # xmm0 = A[k][k] - sum
    
    # Check if diagonal element is positive
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0
    jbe .L_not_positive_definite
    
    # Compute L[k][k] = sqrt(A[k][k])
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, (%rbx)      # A[k][k] = L[k][k]
    
    # For i = k+1 to n-1:
    #   A[i][k] -= sum of L[i][j] * L[k][j] for j < k
    #   A[i][k] /= L[k][k]
    mov %r14, %r15
    inc %r15                 # r15 = i, start from k+1
    
.L_loop_i:
    cmp %r12, %r15
    jge .L_next_k
    
    # Compute A[i][k]
    mov %r15, %rax
    imul %r12, %rax
    add %r14, %rax
    lea (%r13,%rax,8), %rbx  # rbx = &A[i][k]
    
    movsd (%rbx), %xmm0      # xmm0 = A[i][k]
    
    # Sum L[i][j] * L[k][j] for j = 0 to k-1
    xor %r8, %r8             # r8 = j
    xorpd %xmm1, %xmm1      # xmm1 = sum
    
.L_sum_loop_ik:
    cmp %r14, %r8
    jge .L_sum_done_ik
    
    mov %r15, %rax
    imul %r12, %rax
    add %r8, %rax
    movsd (%r13,%rax,8), %xmm2  # xmm2 = L[i][j]
    
    mov %r14, %rax
    imul %r12, %rax
    add %r8, %rax
    movsd (%r13,%rax,8), %xmm3  # xmm3 = L[k][j]
    
    mulsd %xmm3, %xmm2          # xmm2 = L[i][j] * L[k][j]
    addsd %xmm2, %xmm1          # sum += L[i][j] * L[k][j]
    
    inc %r8
    jmp .L_sum_loop_ik
    
.L_sum_done_ik:
    subsd %xmm1, %xmm0      # xmm0 = A[i][k] - sum
    
    # Get L[k][k]
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd (%r13,%rax,8), %xmm2  # xmm2 = L[k][k]
    
    divsd %xmm2, %xmm0      # xmm0 /= L[k][k]
    movsd %xmm0, (%rbx)      # A[i][k] = xmm0
    
    inc %r15
    jmp .L_loop_i
    
.L_next_k:
    inc %r14
    jmp .L_main_loop
    
.L_not_positive_definite:
    mov %r14, %rax
    inc %rax                 # return k+1
    jmp .L_return
    
.L_return_success:
    xor %rax, %rax           # return 0
    
.L_return:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
