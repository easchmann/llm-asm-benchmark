.globl cholesky

cholesky:
    # Arguments:
    # rdi = n
    # rsi = A (pointer to matrix)
    
    # Return value: 0 on success, j+1 if not positive definite at column j
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12        # r12 = n
    movq %rdi, %r14        # r14 = n
    xorq %r13, %r13        # j = 0
    
    # Check if n < 1
    cmpq $1, %r12
    jl .success
    
.column_loop:
    cmpq %r12, %r13
    jge .success
    
    # Calculate index for A[j][j]
    movq %r13, %rax
    imulq %r14, %rax       # rax = j * n
    addq %r13, %rax        # rax = j * n + j
    movq %rsi, %r15
    addq %rax, %r15
    shlq $3, %r15          # r15 points to A[j][j] (multiply offset by 8)
    
    # Calculate d = A[j][j] - sum of A[j][k]^2 for k < j
    movsd (%r15), %xmm0   # xmm0 = A[j][j]
    
    # Sum loop for k from 0 to j-1
    xorq %rbx, %rbx        # k = 0
    xorpd %xmm1, %xmm1    # xmm1 = sum = 0.0
    
.sum_k_loop:
    cmpq %r13, %rbx
    jge .sum_k_end
    
    # Calculate A[j][k]
    movq %r13, %rax
    imulq %r14, %rax       # rax = j * n
    addq %rbx, %rax        # rax = j * n + k
    movq %rsi, %r15
    addq %rax, %r15
    shlq $3, %r15
    movsd (%r15), %xmm2   # xmm2 = A[j][k]
    
    mulsd %xmm2, %xmm2    # xmm2 = A[j][k]^2
    addsd %xmm2, %xmm1    # sum += A[j][k]^2
    
    incq %rbx
    jmp .sum_k_loop
    
.sum_k_end:
    subsd %xmm1, %xmm0    # d = A[j][j] - sum
    
    # Check if d > 0
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0
    jbe .not_positive
    
    # A[j][j] = sqrt(d)
    sqrtsd %xmm0, %xmm0
    movq %r13, %rax
    imulq %r14, %rax
    addq %r13, %rax
    movq %rsi, %r15
    addq %rax, %r15
    shlq $3, %r15
    movsd %xmm0, (%r15)   # Store sqrt(d) in A[j][j]
    
    # Now process rows i from j+1 to n-1
    leaq 1(%r13), %rbx     # i = j + 1
    
.row_loop:
    cmpq %r12, %rbx
    jge .next_column
    
    # Calculate A[i][j]
    movq %rbx, %rax
    imulq %r14, %rax       # rax = i * n
    addq %r13, %rax        # rax = i * n + j
    movq %rsi, %r15
    addq %rax, %r15
    shlq $3, %r15          # r15 points to A[i][j]
    
    movsd (%r15), %xmm0   # xmm0 = A[i][j]
    
    # Sum loop for k from 0 to j-1
    xorq %rcx, %rcx        # k = 0
    xorpd %xmm1, %xmm1   # xmm1 = sum = 0.0
    
.sum_ik_loop:
    cmpq %r13, %rcx
    jge .sum_ik_end
    
    # Calculate A[i][k]
    movq %rbx, %rax
    imulq %r14, %rax       # rax = i * n
    addq %rcx, %rax        # rax = i * n + k
    movq %rsi, %r15
    addq %rax, %r15
    shlq $3, %r15
    movsd (%r15), %xmm2   # xmm2 = A[i][k]
    
    # Calculate A[j][k]
    movq %r13, %rax
    imulq %r14, %rax       # rax = j * n
    addq %rcx, %rax        # rax = j * n + k
    movq %rsi, %r15
    addq %rax, %r15
    shlq $3, %r15
    movsd (%r15), %xmm3   # xmm3 = A[j][k]
    
    mulsd %xmm3, %xmm2    # xmm2 = A[i][k] * A[j][k]
    addsd %xmm2, %xmm1    # sum += A[i][k] * A[j][k]
    
    incq %rcx
    jmp .sum_ik_loop
    
.sum_ik_end:
    subsd %xmm1, %xmm0    # xmm0 = A[i][j] - sum
    
    # Divide by A[j][j]
    movq %r13, %rax
    imulq %r14, %rax
    addq %r13, %rax
    movq %rsi, %r15
    addq %rax, %r15
    shlq $3, %r15
    movsd (%r15), %xmm2   # xmm2 = A[j][j]
    
    divsd %xmm2, %xmm0    # xmm0 = (A[i][j] - sum) / A[j][j]
    movq %rbx, %rax
    imulq %r14, %rax
    addq %r13, %rax
    movq %rsi, %r15
    addq %rax, %r15
    shlq $3, %r15
    movsd %xmm0, (%r15)   # Store result in A[i][j]
    
    incq %rbx
    jmp .row_loop
    
.next_column:
    incq %r13
    jmp .column_loop
    
.success:
    xorl %eax, %eax        # return 0
    jmp .done
    
.not_positive:
    movl %r13d, %eax       # eax = j
    incl %eax              # eax = j + 1
    
.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq
