.globl cholesky

cholesky:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12        # r12 = n
    mov %rsi, %r13        # r13 = A (pointer to matrix)
    
    xor %r14, %r14        # r14 = j (column index)
    
.L_j_loop:
    cmp %r14, %r12
    jle .L_return_0
    
    # Calculate d = A[j*n + j]
    mov %r14, %rax
    imul %r12, %rax       # rax = j*n
    add %r14, %rax        # rax = j*n + j
    movsd (%r13, %rax, 8), %xmm0  # xmm0 = A[j*n + j]
    
    # Subtract: for k = 0 to j-1: d -= A[j*n + k]^2
    xor %r15, %r15        # r15 = k = 0
    
.L_k_loop_1:
    cmp %r15, %r14
    jge .L_k_loop_1_end
    
    # d -= A[j*n + k] * A[j*n + k]
    mov %r14, %rax
    imul %r12, %rax
    add %r15, %rax
    movsd (%r13, %rax, 8), %xmm1
    mulsd %xmm1, %xmm1    # xmm1 = A[j*n + k]^2
    subsd %xmm1, %xmm0    # xmm0 -= xmm1
    
    inc %r15
    jmp .L_k_loop_1
    
.L_k_loop_1_end:
    # Check if d > 0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe .L_not_positive     # if d <= 0, return j+1
    
    # d is positive, compute sqrt(d)
    sqrtsd %xmm0, %xmm0
    
    # Store A[j*n + j] = sqrt(d)
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd %xmm0, (%r13, %rax, 8)
    
    # Save sqrt(d) in xmm14 for use in division
    movsd %xmm0, %xmm14
    
    # For i = j+1 to n-1
    mov %r14, %rbx
    inc %rbx               # rbx = i = j+1
    
.L_i_loop:
    cmp %rbx, %r12
    jle .L_i_loop_end
    
    # s = A[i*n + j]
    mov %rbx, %rax
    imul %r12, %rax       # rax = i*n
    add %r14, %rax        # rax = i*n + j
    movsd (%r13, %rax, 8), %xmm2  # xmm2 = A[i*n + j]
    
    # Subtract: for k = 0 to j-1: s -= A[i*n + k] * A[j*n + k]
    xor %r15, %r15        # r15 = k = 0
    
.L_k_loop_2:
    cmp %r15, %r14
    jge .L_k_loop_2_end
    
    # Load A[i*n + k]
    mov %rbx, %rax
    imul %r12, %rax
    add %r15, %rax
    movsd (%r13, %rax, 8), %xmm3  # xmm3 = A[i*n + k]
    
    # Load A[j*n + k]
    mov %r14, %rax
    imul %r12, %rax
    add %r15, %rax
    movsd (%r13, %rax, 8), %xmm4  # xmm4 = A[j*n + k]
    
    # s -= A[i*n + k] * A[j*n + k]
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    
    inc %r15
    jmp .L_k_loop_2
    
.L_k_loop_2_end:
    # A[i*n + j] = s / d (where d = sqrt(d) is in xmm14)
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
    # Return j + 1 (since 0-indexed, add 1 to get the column number)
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
