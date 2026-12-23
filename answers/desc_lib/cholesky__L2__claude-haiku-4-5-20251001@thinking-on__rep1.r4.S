.globl cholesky
.text

cholesky:
    # rdi = n, rsi = A
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    
    xor %r12, %r12          # k = 0
    
outer_loop:
    cmp %r12, %rdi
    jge finish
    
    # Compute L[k,k] = sqrt(A[k,k] - sum of L[k,j]^2 for j < k)
    xorpd %xmm0, %xmm0      # sum = 0
    xor %r13, %r13          # j = 0
    
ksum_loop:
    cmp %r13, %r12
    jge ksum_end
    
    # Load L[k,j] from A[k*n+j]
    mov %r12, %rax
    imul %rdi, %rax
    add %r13, %rax
    movsd (%rsi,%rax,8), %xmm1
    
    # sum += L[k,j]^2
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r13
    jmp ksum_loop
    
ksum_end:
    # Load A[k,k]
    mov %r12, %rax
    imul %rdi, %rax
    add %r12, %rax
    movsd (%rsi,%rax,8), %xmm1
    
    # A[k,k] -= sum
    subsd %xmm0, %xmm1
    
    # Check if A[k,k] > 0
    xorpd %xmm0, %xmm0
    ucomisd %xmm0, %xmm1
    jbe not_positive_definite
    
    # L[k,k] = sqrt(A[k,k])
    sqrtsd %xmm1, %xmm1
    
    # Store L[k,k] back to A[k,k]
    mov %r12, %rax
    imul %rdi, %rax
    add %r12, %rax
    movsd %xmm1, (%rsi,%rax,8)
    
    # Process rows i > k
    mov %r12, %r13
    inc %r13
    
inner_loop:
    cmp %r13, %rdi
    jge inner_end
    
    # Compute L[i,k] = (A[i,k] - sum of L[i,j]*L[k,j] for j < k) / L[k,k]
    xorpd %xmm0, %xmm0     # sum = 0
    xor %r14, %r14         # j = 0
    
ijsum_loop:
    cmp %r14, %r12
    jge ijsum_end
    
    # Load L[i,j]
    mov %r13, %rax
    imul %rdi, %rax
    add %r14, %rax
    movsd (%rsi,%rax,8), %xmm1
    
    # Load L[k,j]
    mov %r12, %rax
    imul %rdi, %rax
    add %r14, %rax
    movsd (%rsi,%rax,8), %xmm2
    
    # sum += L[i,j] * L[k,j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r14
    jmp ijsum_loop
    
ijsum_end:
    # Load A[i,k]
    mov %r13, %rax
    imul %rdi, %rax
    add %r12, %rax
    movsd (%rsi,%rax,8), %xmm1
    
    # A[i,k] -= sum
    subsd %xmm0, %xmm1
    
    # Load L[k,k]
    mov %r12, %rax
    imul %rdi, %rax
    add %r12, %rax
    movsd (%rsi,%rax,8), %xmm2
    
    # L[i,k] /= L[k,k]
    divsd %xmm2, %xmm1
    
    # Store L[i,k]
    mov %r13, %rax
    imul %rdi, %rax
    add %r12, %rax
    movsd %xmm1, (%rsi,%rax,8)
    
    inc %r13
    jmp inner_loop
    
inner_end:
    inc %r12
    jmp outer_loop
    
finish:
    xor %eax, %eax
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
    
not_positive_definite:
    mov %r12, %rax
    add $1, %rax
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
