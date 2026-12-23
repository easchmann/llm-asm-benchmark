.globl cholesky

cholesky:
    # rdi = n
    # rsi = A (pointer to double array)
    # We need to compute the Cholesky decomposition
    # A = L L^T where L is lower triangular
    
    # Check if n < 1 (shouldn't happen per spec, but be safe)
    cmp $1, %rdi
    jl .return_0
    
    # Save callee-saved registers we'll use
    push %rbx
    push %r12
    push %r13
    push %r14
    sub $8, %rsp
    
    # r12 = n
    # r13 = A
    # r14 = current column/row index k
    # rbx = temp for calculations
    
    mov %rdi, %r12
    mov %rsi, %r13
    xor %r14, %r14      # k = 0
    
.cholesky_loop:
    cmp %r14, %r12
    jle .return_0
    
    # Compute L[k][k]
    # First, compute sum of L[k][j]^2 for j < k
    xorpd %xmm0, %xmm0  # sum = 0.0
    xor %rbx, %rbx      # j = 0
    
.sum_loop_k:
    cmp %r14, %rbx
    jge .sum_done
    
    # Load L[k][j] which is A[k*n + j]
    mov %r14, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13,%rax,8), %xmm1
    
    # Accumulate xmm1^2
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rbx
    jmp .sum_loop_k
    
.sum_done:
    # Load A[k][k]
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd (%r13,%rax,8), %xmm1
    
    # Compute L[k][k] = sqrt(A[k][k] - sum)
    subsd %xmm0, %xmm1
    
    # Check if positive
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm1
    jbe .not_positive_def
    
    # Store sqrt result in xmm1
    sqrtsd %xmm1, %xmm1
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd %xmm1, (%r13,%rax,8)
    
    # Now compute L[i][k] for i > k
    mov %r14, %r8
    inc %r8              # i = k + 1
    
.compute_l_loop:
    cmp %r12, %r8
    jge .next_k
    
    # Compute sum of L[i][j] * L[k][j] for j < k
    xorpd %xmm0, %xmm0
    xor %rbx, %rbx      # j = 0
    
.sum_loop_ik:
    cmp %r14, %rbx
    jge .sum_ik_done
    
    # Load L[i][j]
    mov %r8, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13,%rax,8), %xmm2
    
    # Load L[k][j]
    mov %r14, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13,%rax,8), %xmm3
    
    # Accumulate
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    
    inc %rbx
    jmp .sum_loop_ik
    
.sum_ik_done:
    # Load A[i][k]
    mov %r8, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd (%r13,%rax,8), %xmm2
    
    # Compute (A[i][k] - sum) / L[k][k]
    subsd %xmm0, %xmm2
    
    # Load L[k][k]
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd (%r13,%rax,8), %xmm3
    
    divsd %xmm3, %xmm2
    
    # Store L[i][k] = result
    mov %r8, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd %xmm2, (%r13,%rax,8)
    
    inc %r8
    jmp .compute_l_loop
    
.next_k:
    inc %r14
    jmp .cholesky_loop
    
.not_positive_def:
    # Return k + 1
    mov %r14, %rax
    inc %rax
    add $8, %rsp
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    
.return_0:
    xor %rax, %rax
    add $8, %rsp
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
