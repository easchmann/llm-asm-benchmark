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
    push r12
    push r13
    
    mov r10, rdi   # r10 = m
    mov r11, rsi   # r11 = n
    
    # Step 1: Compute tmp = A * x
    # tmp[i] = sum_j A[i*n + j] * x[j] for i = 0..m-1
    
    xor r12, r12   # i = 0
    
.step1_i_loop:
    cmp r12, r10
    jge .step2_start
    
    # Initialize accumulator for tmp[i]
    xorpd xmm0, xmm0
    xor r13, r13   # j = 0
    
.step1_j_loop:
    cmp r13, r11
    jge .step1_store
    
    # Calculate byte offset for A[i*n + j]
    mov rax, r12
    imul rax, r11
    add rax, r13
    shl rax, 3     # Multiply by 8 (size of double)
    
    # Load A[i*n + j] into xmm1
    movsd xmm1, [rdx + rax]
    
    # Calculate byte offset for x[j]
    mov rax, r13
    shl rax, 3
    
    # Load x[j] into xmm2
    movsd xmm2, [rcx + rax]
    
    # Multiply and accumulate
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r13
    jmp .step1_j_loop
    
.step1_store:
    # Store tmp[i] = xmm0
    mov rax, r12
    shl rax, 3
    movsd [r9 + rax], xmm0
    
    inc r12
    jmp .step1_i_loop
    
.step2_start:
    # Step 2: Compute y = A^T * tmp
    # y[j] = sum_i A[i*n + j] * tmp[i] for j = 0..n-1
    
    xor r12, r12   # j = 0
    
.step2_j_loop:
    cmp r12, r11
    jge .exit
    
    # Initialize accumulator for y[j]
    xorpd xmm0, xmm0
    xor r13, r13   # i = 0
    
.step2_i_loop:
    cmp r13, r10
    jge .step2_store
    
    # Calculate byte offset for A[i*n + j]
    mov rax, r13
    imul rax, r11
    add rax, r12
    shl rax, 3
    
    # Load A[i*n + j] into xmm1
    movsd xmm1, [rdx + rax]
    
    # Calculate byte offset for tmp[i]
    mov rax, r13
    shl rax, 3
    
    # Load tmp[i] into xmm2
    movsd xmm2, [r9 + rax]
    
    # Multiply and accumulate
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r13
    jmp .step2_i_loop
    
.step2_store:
    # Store y[j] = xmm0
    mov rax, r12
    shl rax, 3
    movsd [r8 + rax], xmm0
    
    inc r12
    jmp .step2_j_loop
    
.exit:
    # Restore callee-saved registers
    pop r13
    pop r12
    ret
