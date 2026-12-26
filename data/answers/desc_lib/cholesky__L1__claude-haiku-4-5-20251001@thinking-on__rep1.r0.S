.globl cholesky
cholesky:
    # rdi = n
    # rsi = A
    
    # Save callee-saved registers
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # r12 = n
    # r13 = A
    mov %rdi, %r12
    mov %rsi, %r13
    
    # If n <= 0, return 0
    test %r12, %r12
    jle .return_success
    
    # j loop: for j from 0 to n-1
    xor %r14, %r14  # r14 = j
    
.j_loop:
    cmp %r12, %r14
    jge .return_success
    
    # Calculate offset of A[j][j]
    # offset = j*n + j
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    lea (%r13, %rax, 8), %r15  # r15 = &A[j][j]
    
    # d = A[j][j]
    movsd (%r15), %xmm0
    
    # Sum of A[j][k]^2 for k from 0 to j-1
    xor %rbx, %rbx  # rbx = k
    pxor %xmm1, %xmm1  # xmm1 = 0.0
    
.sum_j_loop:
    cmp %r14, %rbx
    jge .sum_j_done
    
    # Load A[j][k]
    mov %r14, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm2
    
    # xmm2 = A[j][k]^2
    mulsd %xmm2, %xmm2
    
    # xmm1 += xmm2
    addsd %xmm2, %xmm1
    
    inc %rbx
    jmp .sum_j_loop
    
.sum_j_done:
    # d = A[j][j] - sum
    subsd %xmm1, %xmm0
    
    # if d <= 0: return j + 1
    pxor %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    jbe .not_positive
    
    # A[j][j] = sqrt(d)
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, (%r15)
    
    # i loop: for i from j+1 to n-1
    mov %r14, %rbx
    inc %rbx  # rbx = i = j+1
    
.i_loop:
    cmp %r12, %rbx
    jge .next_j
    
    # Calculate offset of A[i][j]
    mov %rbx, %rax
    imul %r12, %rax
    add %r14, %rax
    lea (%r13, %rax, 8), %r15  # r15 = &A[i][j]
    
    # d2 = A[i][j]
    movsd (%r15), %xmm0
    
    # Sum of A[i][k] * A[j][k] for k from 0 to j-1
    xor %r8, %r8  # r8 = k
    pxor %xmm1, %xmm1  # xmm1 = 0.0
    
.sum_i_loop:
    cmp %r14, %r8
    jge .sum_i_done
    
    # Load A[i][k]
    mov %rbx, %rax
    imul %r12, %rax
    add %r8, %rax
    movsd (%r13, %rax, 8), %xmm2
    
    # Load A[j][k]
    mov %r14, %rax
    imul %r12, %rax
    add %r8, %rax
    movsd (%r13, %rax, 8), %xmm3
    
    # xmm2 = A[i][k] * A[j][k]
    mulsd %xmm3, %xmm2
    
    # xmm1 += xmm2
    addsd %xmm2, %xmm1
    
    inc %r8
    jmp .sum_i_loop
    
.sum_i_done:
    # xmm0 = A[i][j] - sum
    subsd %xmm1, %xmm0
    
    # Load A[j][j]
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd (%r13, %rax, 8), %xmm1
    
    # xmm0 = (A[i][j] - sum) / A[j][j]
    divsd %xmm1, %xmm0
    
    # Store A[i][j]
    movsd %xmm0, (%r15)
    
    inc %rbx
    jmp .i_loop
    
.next_j:
    inc %r14
    jmp .j_loop
    
.not_positive:
    mov %r14, %rax
    inc %rax
    jmp .cleanup
    
.return_success:
    xor %rax, %rax
    
.cleanup:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
