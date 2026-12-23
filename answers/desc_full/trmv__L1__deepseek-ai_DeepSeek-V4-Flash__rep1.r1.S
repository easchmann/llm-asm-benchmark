    .text
    .globl trmv
    .type trmv, @function

trmv:
    # rdi = n
    # rsi = L
    # rdx = x
    # rcx = y
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # r8 = n, r9 = n*8 (row stride in bytes)
    movq %rdi, %r8
    leaq (,%r8,8), %r9
    
    # r12 = i (row index)
    xorl %r12d, %r12d
    
.Louter_loop:
    # Check if i >= n
    cmpq %r8, %r12
    jge .Ldone
    
    # Compute row pointer: r13 = L + i*n*8 = rsi + i*r9
    movq %r9, %rax
    imulq %r12, %rax
    leaq (%rsi,%rax), %r13
    
    # Initialize accumulator for row i
    xorpd %xmm0, %xmm0
    
    # r14 = j (column index)
    xorl %r14d, %r14d
    
.Linner_loop:
    # Check if j > i
    cmpq %r12, %r14
    jg .Linner_done
    
    # Load L[i][j] and x[j]
    movsd (%r13,%r14,8), %xmm1   # L[i][j]
    movsd (%rdx,%r14,8), %xmm2   # x[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r14
    jmp .Linner_loop
    
.Linner_done:
    # Store y[i]
    movsd %xmm0, (%rcx,%r12,8)
    
    incq %r12
    jmp .Louter_loop
    
.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size trmv, .-trmv
