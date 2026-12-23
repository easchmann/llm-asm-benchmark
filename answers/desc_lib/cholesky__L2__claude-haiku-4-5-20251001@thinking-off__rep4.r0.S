# x86-64 Cholesky decomposition
# long cholesky(long n, double *A)
# rdi = n, rsi = A
# Returns 0 on success, k+1 if leading (k+1)x(k+1) submatrix is not positive definite

.globl cholesky
.type cholesky, @function

cholesky:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # rdi = n, rsi = A
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = A
    
    test %r12, %r12
    jle .Lerror_return
    
    xor %r14, %r14           # r14 = k (current column/row)
    
.Lmain_loop:
    cmp %r14, %r12
    jle .Lsuccess
    
    # Compute L[k,k]
    # L[k,k] = sqrt(A[k,k] - sum_{j=0}^{k-1} L[k,j]^2)
    
    movsd (%r13, %r14, 8, %r14, 8), %xmm0  # Load A[k,k]
    # offset = k*n + k = k*(n+1) in 8-byte units
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd (%r13, %rax, 8), %xmm0
    
    # Subtract sum of L[k,j]^2 for j = 0 to k-1
    xor %r15, %r15           # r15 = j
    xorpd %xmm1, %xmm1      # xmm1 = sum
    
.Ldiag_sum_loop:
    cmp %r15, %r14
    jle .Ldiag_sum_done
    
    # Load L[k,j] = A[k,j]
    mov %r14, %rax
    imul %r12, %rax
    add %r15, %rax
    movsd (%r13, %rax, 8), %xmm2
    
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r15
    jmp .Ldiag_sum_loop
    
.Ldiag_sum_done:
    subsd %xmm1, %xmm0
    
    # Check if xmm0 > 0
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0
    jbe .Lnot_positive_def
    
    # L[k,k] = sqrt(A[k,k] - sum)
    sqrtsd %xmm0, %xmm0
    
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd %xmm0, (%r13, %rax, 8)
    
    # Compute L[i,k] for i > k
    mov %r14, %r15
    inc %r15                 # r15 = i = k+1
    
.Lcolumn_loop:
    cmp %r15, %r12
    jle .Lcolumn_loop_done
    
    # L[i,k] = (A[i,k] - sum_{j=0}^{k-1} L[i,j]*L[k,j]) / L[k,k]
    
    mov %r15, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd (%r13, %rax, 8), %xmm0  # Load A[i,k]
    
    # Compute sum
    xor %rbx, %rbx           # rbx = j
    xorpd %xmm1, %xmm1      # xmm1 = sum
    
.Lcolumn_sum_loop:
    cmp %rbx, %r14
    jle .Lcolumn_sum_done
    
    # Load L[i,j]
    mov %r15, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm2
    
    # Load L[k,j]
    mov %r14, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm3
    
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %rbx
    jmp .Lcolumn_sum_loop
    
.Lcolumn_sum_done:
    subsd %xmm1, %xmm0
    
    # Load L[k,k]
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd (%r13, %rax, 8), %xmm2
    
    divsd %xmm2, %xmm0
    
    mov %r15, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd %xmm0, (%r13, %rax, 8)
    
    inc %r15
    jmp .Lcolumn_loop
    
.Lcolumn_loop_done:
    inc %r14
    jmp .Lmain_loop
    
.Lsuccess:
    xor %rax, %rax
    jmp .Ldone
    
.Lnot_positive_def:
    mov %r14, %rax
    inc %rax
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    
.Lerror_return:
    mov $1, %rax
    jmp .Ldone
