.text
.globl cholesky

cholesky:
    # Arguments: rdi = n, rsi = A
    # Returns: rax = 0 on success, k+1 if not positive definite at step k
    
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = A
    
    test %r12, %r12
    jz .Ldone_success
    
    xor %r14, %r14          # r14 = k
    
.Lk_loop:
    cmp %r14, %r12
    jle .Ldone_success
    
    # Compute index k*n+k and address of A[k,k]
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    lea (%r13,%rax,8), %r15
    
    # Compute sum of L[k,j]^2 for j = 0 to k-1
    xorpd %xmm0, %xmm0
    
    test %r14, %r14
    jz .Lskip_sum_k
    
    xor %rcx, %rcx
.Lsum_loop_k:
    cmp %rcx, %r14
    jle .Lsum_done_k
    
    mov %r14, %rax
    imul %r12, %rax
    add %rcx, %rax
    movsd (%r13,%rax,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .Lsum_loop_k
    
.Lsum_done_k:
.Lskip_sum_k:
    
    # Compute L[k,k] = sqrt(A[k,k] - sum)
    movsd (%r15), %xmm1
    subsd %xmm0, %xmm1
    
    # Check if positive
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jbe .Lnot_positive_k
    
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, (%r15)
    
    # Inner loop: i from k+1 to n-1
    lea 1(%r14), %r15
    
.Li_loop:
    cmp %r15, %r12
    jle .Lnext_k
    
    # Compute address of A[i,k]
    mov %r15, %rax
    imul %r12, %rax
    add %r14, %rax
    lea (%r13,%rax,8), %r11
    
    # Compute sum of L[i,j]*L[k,j] for j = 0 to k-1
    xorpd %xmm0, %xmm0
    
    test %r14, %r14
    jz .Lskip_sum_i
    
    xor %rcx, %rcx
.Lsum_loop_i:
    cmp %rcx, %r14
    jle .Lsum_done_i
    
    mov %r15, %rax
    imul %r12, %rax
    add %rcx, %rax
    movsd (%r13,%rax,8), %xmm1
    
    mov %r14, %rax
    imul %r12, %rax
    add %rcx, %rax
    movsd (%r13,%rax,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .Lsum_loop_i
    
.Lsum_done_i:
.Lskip_sum_i:
    
    # Compute L[i,k] = (A[i,k] - sum) / L[k,k]
    movsd (%r11), %xmm1
    subsd %xmm0, %xmm1
    
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd (%r13,%rax,8), %xmm2
    divsd %xmm2, %xmm1
    
    movsd %xmm1, (%r11)
    
    inc %r15
    jmp .Li_loop
    
.Lnext_k:
    inc %r14
    jmp .Lk_loop
    
.Lnot_positive_k:
    mov %r14, %rax
    add $1, %rax
    jmp .Ldone
    
.Ldone_success:
    xor %rax, %rax
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret
