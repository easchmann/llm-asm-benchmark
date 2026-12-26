.globl mvt
.text
mvt:
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8 = y_2
    # r9 = A
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Check if n < 1
    cmp $0, %rdi
    jle .Ldone
    
    mov %rdi, %r12       # r12 = n
    mov %rsi, %r13       # r13 = x1
    mov %rdx, %r14       # r14 = x2
    mov %rcx, %r15       # r15 = y_1
    # r8 = y_2 (already set)
    # r9 = A (already set)
    
    # x1 = x1 + A y_1
    xorq %rbx, %rbx      # rbx = i (row index)
.Lloop_i_x1:
    cmpq %r12, %rbx
    jge .Ldone_x1
    
    # Load x1[i]
    mov %rbx, %rax
    imulq $8, %rax
    movsd (%r13, %rax), %xmm0  # xmm0 = x1[i]
    
    xorpd %xmm1, %xmm1   # xmm1 = accumulator for sum
    
    xorq %r10, %r10      # r10 = j (column index)
.Lloop_j_x1:
    cmpq %r12, %r10
    jge .Lend_j_x1
    
    # A[i*n + j] at address r9 + (i*n + j)*8
    mov %rbx, %rax
    imulq %r12, %rax
    addq %r10, %rax
    imulq $8, %rax
    movsd (%r9, %rax), %xmm2   # xmm2 = A[i*n + j]
    
    # y_1[j] at address r15 + j*8
    mov %r10, %rax
    imulq $8, %rax
    movsd (%r15, %rax), %xmm3  # xmm3 = y_1[j]
    
    mulsd %xmm3, %xmm2   # xmm2 = A[i*n + j] * y_1[j]
    addsd %xmm2, %xmm1   # xmm1 += A[i*n + j] * y_1[j]
    
    incq %r10
    jmp .Lloop_j_x1
    
.Lend_j_x1:
    # Add accumulated sum to x1[i]
    addsd %xmm1, %xmm0
    
    # Store result back to x1[i]
    mov %rbx, %rax
    imulq $8, %rax
    movsd %xmm0, (%r13, %rax)
    
    incq %rbx
    jmp .Lloop_i_x1
    
.Ldone_x1:
    # x2 = x2 + A^T y_2
    # For each j: x2[j] += sum_i(A[i*n + j] * y_2[i])
    
    xorq %r10, %r10      # r10 = j (column index)
.Lloop_j_x2:
    cmpq %r12, %r10
    jge .Ldone
    
    # Load x2[j]
    mov %r10, %rax
    imulq $8, %rax
    movsd (%r14, %rax), %xmm0  # xmm0 = x2[j]
    
    xorpd %xmm1, %xmm1   # xmm1 = accumulator for sum
    
    xorq %rbx, %rbx      # rbx = i (row index)
.Lloop_i_x2:
    cmpq %r12, %rbx
    jge .Lend_i_x2
    
    # A[i*n + j] at address r9 + (i*n + j)*8
    mov %rbx, %rax
    imulq %r12, %rax
    addq %r10, %rax
    imulq $8, %rax
    movsd (%r9, %rax), %xmm2   # xmm2 = A[i*n + j]
    
    # y_2[i] at address r8 + i*8
    mov %rbx, %rax
    imulq $8, %rax
    movsd (%r8, %rax), %xmm3   # xmm3 = y_2[i]
    
    mulsd %xmm3, %xmm2   # xmm2 = A[i*n + j] * y_2[i]
    addsd %xmm2, %xmm1   # xmm1 += A[i*n + j] * y_2[i]
    
    incq %rbx
    jmp .Lloop_i_x2
    
.Lend_i_x2:
    # Add accumulated sum to x2[j]
    addsd %xmm1, %xmm0
    
    # Store result back to x2[j]
    mov %r10, %rax
    imulq $8, %rax
    movsd %xmm0, (%r14, %rax)
    
    incq %r10
    jmp .Lloop_j_x2
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
