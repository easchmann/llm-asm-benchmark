.globl atax
.type atax, @function
atax:
    # Arguments:
    # rdi = m
    # rsi = n
    # rdx = A (m x n matrix, row-major)
    # rcx = x (n elements)
    # r8 = y (n elements)
    # r9 = tmp (m elements)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, %r12      # r12 = m
    mov %rsi, %r13     # r13 = n
    mov %rdx, %r14     # r14 = A
    mov %rcx, %r15     # r15 = x
    # r8 = y (already in r8)
    # r9 = tmp (already in r9)
    
    # Initialize y to 0.0
    xor %rbx, %rbx
    xorpd %xmm0, %xmm0  # xmm0 = 0.0
.Linit_y_loop:
    cmp %r13, %rbx      # Compare rbx with r13 (is rbx < n?)
    jge .Lend_init_y
    movsd %xmm0, (%r8, %rbx, 8)
    inc %rbx
    jmp .Linit_y_loop
    
.Lend_init_y:
    # Outer loop: for each row i in A
    xor %rbx, %rbx      # rbx = i
    
.Louter_loop:
    cmp %r12, %rbx      # Compare rbx with r12 (is rbx < m?)
    jge .Lend_outer_loop
    
    # Inner loop 1: tmp[i] += A[i*n + j] * x[j]
    xor %r10, %r10     # r10 = j
    xorpd %xmm0, %xmm0  # xmm0 accumulates tmp[i]
    
.Linner_loop1:
    cmp %r13, %r10      # Compare r10 with r13 (is r10 < n?)
    jge .Lend_inner_loop1
    
    # Calculate A[i*n + j]
    mov %rbx, %rax
    imul %r13, %rax
    add %r10, %rax
    
    # Load A[i*n + j] and x[j]
    movsd (%r14, %rax, 8), %xmm1   # xmm1 = A[i*n + j]
    movsd (%r15, %r10, 8), %xmm2   # xmm2 = x[j]
    
    # tmp[i] += A[i*n + j] * x[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r10
    jmp .Linner_loop1
    
.Lend_inner_loop1:
    # Store tmp[i]
    movsd %xmm0, (%r9, %rbx, 8)
    
    # Inner loop 2: y[j] += A[i*n + j] * tmp[i]
    xor %r10, %r10     # r10 = j
    movsd (%r9, %rbx, 8), %xmm2    # xmm2 = tmp[i]
    
.Linner_loop2:
    cmp %r13, %r10      # Compare r10 with r13 (is r10 < n?)
    jge .Lend_inner_loop2
    
    # Calculate A[i*n + j]
    mov %rbx, %rax
    imul %r13, %rax
    add %r10, %rax
    
    # Load A[i*n + j] and y[j]
    movsd (%r14, %rax, 8), %xmm1   # xmm1 = A[i*n + j]
    movsd (%r8, %r10, 8), %xmm0    # xmm0 = y[j]
    
    # y[j] += A[i*n + j] * tmp[i]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r8, %r10, 8)
    
    inc %r10
    jmp .Linner_loop2
    
.Lend_inner_loop2:
    inc %rbx
    jmp .Louter_loop
    
.Lend_outer_loop:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
