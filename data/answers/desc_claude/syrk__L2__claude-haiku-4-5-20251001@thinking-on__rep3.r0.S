.globl syrk
syrk:
    # Arguments (System V AMD64 calling convention):
    # rdi = n (dimension of C)
    # rsi = m (dimension of A)
    # xmm0 = alpha (scalar)
    # xmm1 = beta (scalar)
    # rdx = C pointer
    # rcx = A pointer
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Store arguments in callee-saved registers
    mov %rdi, %r12      # r12 = n
    mov %rsi, %r13      # r13 = m
    mov %rdx, %r14      # r14 = C
    mov %rcx, %r15      # r15 = A
    
    # Store alpha and beta scalars
    movsd %xmm0, %xmm2  # xmm2 = alpha
    movsd %xmm1, %xmm3  # xmm3 = beta
    
    # Outer loop: for i = 0 to n-1
    xor %r8, %r8        # r8 = i
    
.L_loop_i:
    cmp %r12, %r8
    jge .L_end_i
    
    # Compute byte offset for A[i][0]
    mov %r8, %r10
    imul %r13, %r10     # r10 = i*m
    shl $3, %r10        # r10 = i*m*8 (byte offset)
    
    # Middle loop: for j = 0 to i (lower triangle)
    xor %r9, %r9        # r9 = j
    
.L_loop_j:
    cmp %r8, %r9
    jg .L_end_j
    
    # Initialize dot product accumulator
    xorpd %xmm4, %xmm4  # xmm4 = 0.0
    
    # Compute byte offset for A[j][0]
    mov %r9, %r11
    imul %r13, %r11     # r11 = j*m
    shl $3, %r11        # r11 = j*m*8 (byte offset)
    
    # Inner loop: for k = 0 to m-1
    xor %rcx, %rcx      # rcx = k*8 (byte counter)
    mov %r13, %rdx
    shl $3, %rdx        # rdx = m*8 (byte count per row)
    
.L_loop_k:
    cmp %rdx, %rcx
    jge .L_end_k
    
    # Load A[i][k]
    mov %r10, %rax
    add %rcx, %rax      # rax = i*m*8 + k*8
    movsd (%r15, %rax, 1), %xmm5
    
    # Load A[j][k]
    mov %r11, %rax
    add %rcx, %rax      # rax = j*m*8 + k*8
    movsd (%r15, %rax, 1), %xmm6
    
    # Accumulate dot product
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm4
    
    add $8, %rcx        # Move to next element
    jmp .L_loop_k
    
.L_end_k:
    # xmm4 contains dot product of A[i] and A[j]
    
    # Calculate C[i][j] index: i*n + j
    mov %r8, %rax
    imul %r12, %rax     # rax = i*n
    add %r9, %rax       # rax = i*n + j
    
    # Load current C[i][j]
    movsd (%r14, %rax, 8), %xmm5
    
    # Compute: C[i][j] = alpha * dot_product + beta * C[i][j]
    mulsd %xmm2, %xmm4  # xmm4 = alpha * dot_product
    mulsd %xmm3, %xmm5  # xmm5 = beta * C[i][j]
    addsd %xmm5, %xmm4
    
    # Store result back to C[i][j]
    movsd %xmm4, (%r14, %rax, 8)
    
    # Next j
    inc %r9
    jmp .L_loop_j
    
.L_end_j:
    # Next i
    inc %r8
    jmp .L_loop_i
    
.L_end_i:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    ret
