.globl cholesky
.text
cholesky:
    # rdi = n
    # rsi = A (pointer to matrix)
    # Return value in rax
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # rdi = n, rsi = A
    mov %rdi, %r12        # r12 = n
    mov %rsi, %r13        # r13 = A
    xor %r14, %r14        # r14 = k (current column)
    
    # Check if n < 1
    cmp $1, %r12
    jl .Lreturn_zero
    
.Lmain_loop:
    cmp %r14, %r12
    jle .Lreturn_zero
    
    # Compute A[k,k] -= sum of A[k,j]^2 for j < k
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax        # rax = k*n + k (index of A[k,k])
    
    movsd (%r13, %rax, 8), %xmm0  # xmm0 = A[k,k]
    
    # Sum A[k,j]^2 for j = 0 to k-1
    xorpd %xmm1, %xmm1   # xmm1 = 0.0
    xor %r15, %r15        # r15 = j
    
.Lsum_loop_k:
    cmp %r14, %r15
    jge .Lsum_done_k
    
    mov %r14, %rax
    imul %r12, %rax
    add %r15, %rax        # rax = k*n + j
    
    movsd (%r13, %rax, 8), %xmm2  # xmm2 = A[k,j]
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r15
    jmp .Lsum_loop_k
    
.Lsum_done_k:
    subsd %xmm1, %xmm0    # xmm0 = A[k,k] - sum
    
    # Check if A[k,k] <= 0
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0
    jbe .Lnot_positive_definite
    
    # A[k,k] = sqrt(A[k,k])
    sqrtsd %xmm0, %xmm0
    
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd %xmm0, (%r13, %rax, 8)  # Store A[k,k] back
    
    # For i = k+1 to n-1: compute A[i,k]
    mov %r14, %r15
    inc %r15              # r15 = k+1
    
.Lcompute_column_loop:
    cmp %r12, %r15
    jge .Lcolumn_done
    
    # Compute A[i,k] -= sum of A[i,j]*A[k,j] for j < k
    mov %r15, %rax
    imul %r12, %rax
    add %r14, %rax        # rax = i*n + k (index of A[i,k])
    
    movsd (%r13, %rax, 8), %xmm0  # xmm0 = A[i,k]
    
    xorpd %xmm1, %xmm1   # xmm1 = 0.0
    xor %rbx, %rbx        # rbx = j
    
.Lsum_loop_ij:
    cmp %r14, %rbx
    jge .Lsum_done_ij
    
    mov %r15, %rax
    imul %r12, %rax
    add %rbx, %rax        # rax = i*n + j
    movsd (%r13, %rax, 8), %xmm2  # xmm2 = A[i,j]
    
    mov %r14, %rax
    imul %r12, %rax
    add %rbx, %rax        # rax = k*n + j
    movsd (%r13, %rax, 8), %xmm3  # xmm3 = A[k,j]
    
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %rbx
    jmp .Lsum_loop_ij
    
.Lsum_done_ij:
    subsd %xmm1, %xmm0    # xmm0 = A[i,k] - sum
    
    # A[i,k] /= A[k,k]
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd (%r13, %rax, 8), %xmm2  # xmm2 = A[k,k]
    divsd %xmm2, %xmm0
    
    mov %r15, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd %xmm0, (%r13, %rax, 8)  # Store A[i,k] back
    
    inc %r15
    jmp .Lcompute_column_loop
    
.Lcolumn_done:
    inc %r14
    jmp .Lmain_loop
    
.Lreturn_zero:
    xor %rax, %rax
    jmp .Lexit
    
.Lnot_positive_definite:
    mov %r14, %rax
    inc %rax              # rax = k + 1
    jmp .Lexit
    
.Lexit:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
