.globl cholesky

cholesky:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12        # r12 = n
    mov %rsi, %r13        # r13 = A
    
    xor %r14, %r14        # r14 = j = 0
    
.L_j_loop:
    cmp %r14, %r12
    jle .L_return_0
    
    # Calculate d = A[j*n + j]
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd (%r13, %rax, 8), %xmm0
    
    # Inner loop k: for k = 0 to j-1
    xor %r15, %r15        # r15 = k = 0
    
.L_k_loop_1:
    cmp %r15, %r14
    jge .L_k_loop_1_end
    
    # d -= A[j*n + k] * A[j*n + k]
    mov %r14, %rax
    imul %r12, %rax
    add %r15, %rax
    movsd (%r13, %rax, 8), %xmm1
    mulsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    
    inc %r15
    jmp .L_k_loop_1
    
.L_k_loop_1_end:
    # Check if d > 0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe .L_not_positive     # if d <= 0 (or unordered), jump
    
    # d is positive, compute sqrt(d)
    sqrtsd %xmm0, %xmm0
    
    # Store A[j*n + j] = sqrt(d)
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd %xmm0, (%r13, %rax, 8)
    
    # Save sqrt(d) in xmm14 for division later
    movsd %xmm0, %xmm14
    
    # Inner loop i: for i = j+1 to n-1
    mov %r14, %rbx
    add $1, %rbx           # rbx = i = j+1
    
.L_i_loop:
    cmp %rbx, %r12
    jle .L_i_loop_end
    
    # s = A[i*n + j]
    mov %rbx, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd (%r13, %rax, 8), %xmm2
    
    # Inner loop k: for k = 0 to j-1
    xor %r15, %r15        # r15 = k = 0
    
.L_k_loop_2:
    cmp %r15, %r14
    jge .L_k_loop_2_end
    
    # s -= A[i*n + k] * A[j*n + k]
    mov %rbx, %rax
    imul %r12, %rax
    add %r15, %rax
    movsd (%r13, %rax, 8), %xmm3
    
    mov %r14, %rax
    imul %r12, %rax
    add %r15, %rax
    movsd (%r13, %rax, 8), %xmm4
    
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    
    inc %r15
    jmp .L_k_loop_2
    
.L_k_loop_2_end:
    # A[i*n + j] = s / d
    divsd %xmm14, %xmm2
    
    mov %rbx, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd %xmm2, (%r13, %rax, 8)
    
    inc %rbx
    jmp .L_i_loop
    
.L_i_loop_end:
    inc %r14
    jmp .L_j_loop
    
.L_not_positive:
    # Return j + 1
    mov %r14, %rax
    add $1, %rax
    jmp .L_return
    
.L_return_0:
    xor %rax, %rax
    
.L_return:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    ret
