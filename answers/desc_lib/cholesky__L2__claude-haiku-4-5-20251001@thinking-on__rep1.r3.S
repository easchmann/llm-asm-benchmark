.globl cholesky
.text
cholesky:
    # rdi = n, rsi = A
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    
    xor %r12, %r12  # k = 0
    
outer_loop:
    cmp %r12, %rdi
    jge finish
    
    # Compute L[k,k] = sqrt(A[k,k] - sum of L[k,j]^2 for j < k)
    mov %r12, %rax
    imul %rdi, %rax
    add %r12, %rax
    movsd (%rsi, %rax, 8), %xmm0
    
    xorpd %xmm1, %xmm1
    xor %r13, %r13
    
ksum:
    cmp %r13, %r12
    jge ksum_end
    
    mov %r12, %rax
    imul %rdi, %rax
    add %r13, %rax
    movsd (%rsi, %rax, 8), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r13
    jmp ksum
    
ksum_end:
    subsd %xmm1, %xmm0
    
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0
    jbe not_positive_definite
    
    sqrtsd %xmm0, %xmm0
    
    mov %r12, %rax
    imul %rdi, %rax
    add %r12, %rax
    movsd %xmm0, (%rsi, %rax, 8)
    
    # Process rows i > k
    mov %r12, %r13
    inc %r13
    
inner_loop:
    cmp %r13, %rdi
    jge inner_end
    
    # Compute L[i,k] = (A[i,k] - sum of L[i,j]*L[k,j] for j < k) / L[k,k]
    xorpd %xmm1, %xmm1
    xor %r14, %r14
    
ijsum:
    cmp %r14, %r12
    jge ijsum_end
    
    mov %r13, %rax
    imul %rdi, %rax
    add %r14, %rax
    movsd (%rsi, %rax, 8), %xmm2
    
    mov %r12, %rax
    imul %rdi, %rax
    add %r14, %rax
    movsd (%rsi, %rax, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r14
    jmp ijsum
    
ijsum_end:
    mov %r13, %rax
    imul %rdi, %rax
    add %r12, %rax
    movsd (%rsi, %rax, 8), %xmm2
    subsd %xmm1, %xmm2
    
    mov %r12, %rax
    imul %rdi, %rax
    add %r12, %rax
    movsd (%rsi, %rax, 8), %xmm0
    divsd %xmm0, %xmm2
    
    mov %r13, %rax
    imul %rdi, %rax
    add %r12, %rax
    movsd %xmm2, (%rsi, %rax, 8)
    
    inc %r13
    jmp inner_loop
    
inner_end:
    inc %r12
    jmp outer_loop
    
finish:
    xor %eax, %eax
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
    
not_positive_definite:
    mov %r12, %rax
    inc %rax
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
