.text
.globl gesummv

gesummv:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    
    push %rbp
    mov %rsp, %rbp
    
    # Check if n <= 0
    test %rdi, %rdi
    jle .exit
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    
    # Save alpha and beta on the stack
    sub $16, %rsp
    movsd %xmm0, (%rsp)  # alpha
    movsd %xmm1, 8(%rsp) # beta
    
    mov %rdi, %r12  # r12 = n
    mov %rsi, %r13  # r13 = A
    mov %rdx, %r14  # r14 = B
    
    # First loop: tmp = A * x
    xor %rbx, %rbx  # rbx = i (row index)
    
.loop1:
    cmp %rbx, %r12
    jge .end_loop1
    
    # Initialize tmp[i] = 0
    xorpd %xmm2, %xmm2  # xmm2 = sum = 0.0
    
    # Inner loop: sum A[i*n + j] * x[j]
    xor %r10, %r10  # r10 = j (column index)
    
.loop1_inner:
    cmp %r10, %r12
    jge .end_loop1_inner
    
    # Calculate A[i*n + j] = i*n + j
    mov %rbx, %rax
    imul %r12, %rax  # rax = i * n
    add %r10, %rax   # rax = i*n + j
    
    # Load A[i*n + j] and x[j]
    movsd (%r13, %rax, 8), %xmm3  # xmm3 = A[i*n + j]
    movsd (%r8, %r10, 8), %xmm4   # xmm4 = x[j]
    
    # Multiply and accumulate
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r10
    jmp .loop1_inner
    
.end_loop1_inner:
    # Store tmp[i]
    movsd %xmm2, (%rcx, %rbx, 8)
    
    inc %rbx
    jmp .loop1
    
.end_loop1:
    # Second loop: y = alpha * tmp + beta * B * x
    xor %rbx, %rbx  # rbx = i (row index)
    
.loop2:
    cmp %rbx, %r12
    jge .end_loop2
    
    # Initialize sum_B = 0
    xorpd %xmm2, %xmm2  # xmm2 = sum_B = 0.0
    
    # Inner loop: sum B[i*n + j] * x[j]
    xor %r10, %r10  # r10 = j (column index)
    
.loop2_inner:
    cmp %r10, %r12
    jge .end_loop2_inner
    
    # Calculate B[i*n + j] = i*n + j
    mov %rbx, %rax
    imul %r12, %rax  # rax = i * n
    add %r10, %rax   # rax = i*n + j
    
    # Load B[i*n + j] and x[j]
    movsd (%r14, %rax, 8), %xmm3  # xmm3 = B[i*n + j]
    movsd (%r8, %r10, 8), %xmm4   # xmm4 = x[j]
    
    # Multiply and accumulate
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r10
    jmp .loop2_inner
    
.end_loop2_inner:
    # Load alpha and beta
    movsd (%rsp), %xmm0  # alpha
    movsd 8(%rsp), %xmm1 # beta
    
    # Load tmp[i]
    movsd (%rcx, %rbx, 8), %xmm3
    
    # Compute alpha * tmp[i]
    movsd %xmm0, %xmm5
    mulsd %xmm3, %xmm5
    
    # Compute beta * sum_B
    movsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    
    # Compute y[i] = alpha * tmp[i] + beta * sum_B
    addsd %xmm6, %xmm5
    
    # Store y[i]
    movsd %xmm5, (%r9, %rbx, 8)
    
    inc %rbx
    jmp .loop2
    
.end_loop2:
    add $16, %rsp
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
.exit:
    pop %rbp
    ret
