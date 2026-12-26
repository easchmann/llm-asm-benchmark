.globl mvt
.text
.align 16

mvt:
    # Arguments (System V AMD64 ABI):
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
    
    # r12 = n
    # r13 = x1
    # r14 = x2
    # r15 = y_1
    # rbx = y_2
    # r10 = A
    
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    mov %r8, %rbx
    mov %r9, %r10
    
    # First part: x1 += A * y_1
    # Loop over rows i from 0 to n-1
    xor %r11, %r11      # i = 0
    
.loop_i_1:
    cmp %r12, %r11
    jge .end_loop_i_1
    
    # Load current x1[i]
    mov %r11, %rax
    imul $8, %rax
    movsd (%r13, %rax), %xmm0   # xmm0 = x1[i]
    
    # Compute dot product of A[i, :] and y_1
    xor %r8, %r8        # j = 0
    pxor %xmm1, %xmm1   # accumulator = 0.0
    
.loop_j_1:
    cmp %r12, %r8
    jge .end_loop_j_1
    
    # A[i*n + j] = A[i][j]
    mov %r11, %rax
    imul %r12, %rax
    add %r8, %rax
    imul $8, %rax
    movsd (%r10, %rax), %xmm2   # xmm2 = A[i*n + j]
    
    # y_1[j]
    mov %r8, %rax
    imul $8, %rax
    movsd (%r15, %rax), %xmm3   # xmm3 = y_1[j]
    
    # Multiply and accumulate
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r8
    jmp .loop_j_1
    
.end_loop_j_1:
    # xmm1 contains the dot product
    # x1[i] += xmm1
    addsd %xmm1, %xmm0
    
    # Store result back to x1[i]
    mov %r11, %rax
    imul $8, %rax
    movsd %xmm0, (%r13, %rax)
    
    inc %r11
    jmp .loop_i_1
    
.end_loop_i_1:
    
    # Second part: x2 += A^T * y_2
    # Loop over columns j from 0 to n-1
    xor %r11, %r11      # j = 0
    
.loop_j_2:
    cmp %r12, %r11
    jge .end_loop_j_2
    
    # Load current x2[j]
    mov %r11, %rax
    imul $8, %rax
    movsd (%r14, %rax), %xmm0   # xmm0 = x2[j]
    
    # Compute dot product of A[:, j] and y_2
    xor %r8, %r8        # i = 0
    pxor %xmm1, %xmm1   # accumulator = 0.0
    
.loop_i_2:
    cmp %r12, %r8
    jge .end_loop_i_2
    
    # A[i*n + j] = A[i][j]
    mov %r8, %rax
    imul %r12, %rax
    add %r11, %rax
    imul $8, %rax
    movsd (%r10, %rax), %xmm2   # xmm2 = A[i*n + j]
    
    # y_2[i]
    mov %r8, %rax
    imul $8, %rax
    movsd (%rbx, %rax), %xmm3   # xmm3 = y_2[i]
    
    # Multiply and accumulate
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r8
    jmp .loop_i_2
    
.end_loop_i_2:
    # xmm1 contains the dot product
    # x2[j] += xmm1
    addsd %xmm1, %xmm0
    
    # Store result back to x2[j]
    mov %r11, %rax
    imul $8, %rax
    movsd %xmm0, (%r14, %rax)
    
    inc %r11
    jmp .loop_j_2
    
.end_loop_j_2:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
