.text
.globl jacobi2d

jacobi2d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r14        # r14 = tsteps
    movq %rsi, %r15        # r15 = n
    # rdx = A (preserved)
    # rcx = B (preserved)
    
    # Check tsteps > 0
    cmpq $0, %r14
    jle .Lend
    
    # Check n >= 3
    cmpq $3, %r15
    jl .Lend
    
    # Precompute n-1 for loop bounds
    leaq -1(%r15), %rbx    # rbx = n - 1
    
.Ltstep_loop:
    # Phase 1: Compute B from A
    movq $1, %r12         # i = 1
    
.Li_loop_b:
    cmpq %rbx, %r12
    jge .Li_loop_a_start
    
    movq $1, %r13         # j = 1
    
.Lj_loop_b:
    cmpq %rbx, %r13
    jge .Li_loop_b_next
    
    # Compute linear index: i*n + j
    movq %r12, %rax
    imulq %r15, %rax
    addq %r13, %rax        # rax = i*n + j
    
    # Load A[i][j]
    movsd (%rdx,%rax,8), %xmm0
    
    # Add A[i-1][j]
    movq %rax, %r8
    subq %r15, %r8
    addsd (%rdx,%r8,8), %xmm0
    
    # Add A[i+1][j]
    movq %rax, %r8
    addq %r15, %r8
    addsd (%rdx,%r8,8), %xmm0
    
    # Add A[i][j-1]
    leaq -1(%rax), %r8
    addsd (%rdx,%r8,8), %xmm0
    
    # Add A[i][j+1]
    leaq 1(%rax), %r8
    addsd (%rdx,%r8,8), %xmm0
    
    # Multiply sum by 0.2
    movsd .L0p2(%rip), %xmm1
    mulsd %xmm1, %xmm0
    
    # Store result in B[i][j]
    movsd %xmm0, (%rcx,%rax,8)
    
    incq %r13
    jmp .Lj_loop_b
    
.Li_loop_b_next:
    incq %r12
    jmp .Li_loop_b
    
.Li_loop_a_start:
    # Phase 2: Compute A from B
    movq $1, %r12         # i = 1
    
.Li_loop_a:
    cmpq %rbx, %r12
    jge .Ltstep_loop_next
    
    movq $1, %r13         # j = 1
    
.Lj_loop_a:
    cmpq %rbx, %r13
    jge .Li_loop_a_next
    
    # Compute linear index: i*n + j
    movq %r12, %rax
    imulq %r15, %rax
    addq %r13, %rax        # rax = i*n + j
    
    # Load B[i][j]
    movsd (%rcx,%rax,8), %xmm0
    
    # Add B[i-1][j]
    movq %rax, %r8
    subq %r15, %r8
    addsd (%rcx,%r8,8), %xmm0
    
    # Add B[i+1][j]
    movq %rax, %r8
    addq %r15, %r8
    addsd (%rcx,%r8,8), %xmm0
    
    # Add B[i][j-1]
    leaq -1(%rax), %r8
    addsd (%rcx,%r8,8), %xmm0
    
    # Add B[i][j+1]
    leaq 1(%rax), %r8
    addsd (%rcx,%r8,8), %xmm0
    
    # Multiply sum by 0.2
    movsd .L0p2(%rip), %xmm1
    mulsd %xmm1, %xmm0
    
    # Store result in A[i][j]
    movsd %xmm0, (%rdx,%rax,8)
    
    incq %r13
    jmp .Lj_loop_a
    
.Li_loop_a_next:
    incq %r12
    jmp .Li_loop_a
    
.Ltstep_loop_next:
    decq %r14
    jnz .Ltstep_loop
    
.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.section .rodata
.align 8
.L0p2:
    .double 0.2
