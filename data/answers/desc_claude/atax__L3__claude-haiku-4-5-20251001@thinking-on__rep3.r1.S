.globl atax
atax:
    # System V x86-64 calling convention:
    # rdi = m (number of rows in A)
    # rsi = n (number of columns in A)
    # rdx = A (pointer to matrix, m x n, row-major)
    # rcx = x (pointer to vector, length n)
    # r8 = y (pointer to vector, length n, output)
    # r9 = tmp (pointer to vector, length m, scratch)
    
    # Save callee-saved registers
    pushq %r12
    pushq %r13
    
    movq %rdi, %r10   # r10 = m (number of rows in A)
    movq %rsi, %r11   # r11 = n (number of columns in A)
    
    # Step 1: Compute tmp = A * x
    # tmp[i] = sum_j A[i*n + j] * x[j] for i = 0..m-1
    
    xorq %r12, %r12   # i = 0
    
.step1_i_loop:
    cmpq %r10, %r12
    jge .step2_start
    
    # Initialize accumulator for tmp[i]
    xorpd %xmm0, %xmm0
    xorq %r13, %r13   # j = 0
    
.step1_j_loop:
    cmpq %r11, %r13
    jge .step1_store
    
    # Calculate byte offset for A[i*n + j]
    movq %r12, %rax
    imulq %r11, %rax
    addq %r13, %rax
    shlq $3, %rax     # Multiply by 8 (size of double)
    
    # Load A[i*n + j] into xmm1
    movsd (%rdx, %rax), %xmm1
    
    # Calculate byte offset for x[j]
    movq %r13, %rax
    shlq $3, %rax
    
    # Load x[j] into xmm2
    movsd (%rcx, %rax), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r13
    jmp .step1_j_loop
    
.step1_store:
    # Store tmp[i] = xmm0
    movq %r12, %rax
    shlq $3, %rax
    movsd %xmm0, (%r9, %rax)
    
    incq %r12
    jmp .step1_i_loop
    
.step2_start:
    # Step 2: Compute y = A^T * tmp
    # y[j] = sum_i A[i*n + j] * tmp[i] for j = 0..n-1
    
    xorq %r12, %r12   # j = 0
    
.step2_j_loop:
    cmpq %r11, %r12
    jge .exit
    
    # Initialize accumulator for y[j]
    xorpd %xmm0, %xmm0
    xorq %r13, %r13   # i = 0
    
.step2_i_loop:
    cmpq %r10, %r13
    jge .step2_store
    
    # Calculate byte offset for A[i*n + j]
    movq %r13, %rax
    imulq %r11, %rax
    addq %r12, %rax
    shlq $3, %rax
    
    # Load A[i*n + j] into xmm1
    movsd (%rdx, %rax), %xmm1
    
    # Calculate byte offset for tmp[i]
    movq %r13, %rax
    shlq $3, %rax
    
    # Load tmp[i] into xmm2
    movsd (%r9, %rax), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r13
    jmp .step2_i_loop
    
.step2_store:
    # Store y[j] = xmm0
    movq %r12, %rax
    shlq $3, %rax
    movsd %xmm0, (%r8, %rax)
    
    incq %r12
    jmp .step2_j_loop
    
.exit:
    # Restore callee-saved registers
    popq %r13
    popq %r12
    ret
