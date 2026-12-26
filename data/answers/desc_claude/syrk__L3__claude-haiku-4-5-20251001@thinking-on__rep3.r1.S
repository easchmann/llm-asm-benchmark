.globl syrk

syrk:
    # Arguments:
    # rdi = n
    # rsi = m
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = C
    # rcx = A
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12   # r12 = n
    mov %rsi, %r13   # r13 = m
    mov %rdx, %r14   # r14 = C
    mov %rcx, %r15   # r15 = A
    
    # Loop over rows i
    xor %r8, %r8     # i = 0
.Li:
    cmp %r8, %r12
    jge .Lend_i
    
    # Loop over columns j (j <= i for lower triangle)
    xor %r9, %r9     # j = 0
.Lj:
    cmp %r9, %r8
    jl .Lend_j       # Jump if j > i
    
    # Compute pointer to A[i*m] (row i of A)
    mov %r8, %rax
    imul %r13, %rax  # rax = i*m
    lea (%r15, %rax, 8), %r10  # r10 = A + i*m*8
    
    # Compute pointer to A[j*m] (row j of A)
    mov %r9, %rax
    imul %r13, %rax  # rax = j*m
    lea (%r15, %rax, 8), %r11  # r11 = A + j*m*8
    
    # Dot product of A[i] and A[j]
    xorpd %xmm4, %xmm4  # accumulator = 0
    xor %rax, %rax      # k = 0
.Lk:
    cmp %rax, %r13
    jge .Lend_k
    
    # Load A[i][k] and A[j][k]
    movsd (%r10, %rax, 8), %xmm5
    movsd (%r11, %rax, 8), %xmm6
    
    # Multiply and accumulate
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    inc %rax
    jmp .Lk
    
.Lend_k:
    # Compute offset for C[i*n+j]
    mov %r8, %rax
    imul %r12, %rax  # rax = i*n
    add %r9, %rax    # rax = i*n + j
    
    # C[i*n+j] = beta*C[i*n+j] + alpha*dot_product
    movsd (%r14, %rax, 8), %xmm5
    mulsd %xmm1, %xmm5  # beta * C[i*n+j]
    mulsd %xmm0, %xmm4  # alpha * dot_product
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r14, %rax, 8)
    
    inc %r9
    jmp .Lj
    
.Lend_j:
    inc %r8
    jmp .Li
    
.Lend_i:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
