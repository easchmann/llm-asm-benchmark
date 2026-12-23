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
    push %rbx
    push %r12
    push %r13
    push %r14
    
    # Save arguments in preserved registers
    mov %rdi, %r12  # r12 = n
    mov %rsi, %r13  # r13 = A
    mov %rdx, %r14  # r14 = B
    # rcx = tmp, r8 = x, r9 = y (already in arg registers)
    
    # First loop: tmp = A * x
    xor %rbx, %rbx  # rbx = i
    
.loop1:
    cmp %rbx, %r12
    jge .end_loop1
    
    xorpd %xmm2, %xmm2  # accumulator for this row
    xor %r10, %r10  # r10 = j
    
.loop1_inner:
    cmp %r10, %r12
    jge .end_loop1_inner
    
    # Calculate index i*n + j
    mov %rbx, %rax
    imul %r12, %rax  # rax = i * n
    add %r10, %rax   # rax = i * n + j
    
    # Load A[i*n+j] and x[j]
    movsd (%r13, %rax, 8), %xmm3
    movsd (%r8, %r10, 8), %xmm4
    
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
    xor %rbx, %rbx  # rbx = i
    
.loop2:
    cmp %rbx, %r12
    jge .end_loop2
    
    xorpd %xmm2, %xmm2  # accumulator for B*x at this row
    xor %r10, %r10  # r10 = j
    
.loop2_inner:
    cmp %r10, %r12
    jge .end_loop2_inner
    
    # Calculate index i*n + j
    mov %rbx, %rax
    imul %r12, %rax  # rax = i * n
    add %r10, %rax   # rax = i * n + j
    
    # Load B[i*n+j] and x[j]
    movsd (%r14, %rax, 8), %xmm3
    movsd (%r8, %r10, 8), %xmm4
    
    # Multiply and accumulate
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r10
    jmp .loop2_inner
    
.end_loop2_inner:
    # Load tmp[i]
    movsd (%rcx, %rbx, 8), %xmm3
    
    # Compute alpha * tmp[i]
    movsd %xmm0, %xmm5
    mulsd %xmm3, %xmm5
    
    # Compute beta * (B*x)[i]
    movsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    
    # y[i] = alpha*tmp[i] + beta*(B*x)[i]
    addsd %xmm6, %xmm5
    
    # Store y[i]
    movsd %xmm5, (%r9, %rbx, 8)
    
    inc %rbx
    jmp .loop2
    
.end_loop2:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
