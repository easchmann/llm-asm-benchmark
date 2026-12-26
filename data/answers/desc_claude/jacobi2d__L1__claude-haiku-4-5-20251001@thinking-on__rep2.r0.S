.globl jacobi2d
.text
jacobi2d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    
    movq %rsi, %r10        # r10 = n
    leaq -1(%r10), %r12    # r12 = n - 1 (loop bound)
    
    # Load 0.2 constant
    movsd const_02(%rip), %xmm7
    
    # Outer loop: tsteps
    xorq %r11, %r11        # r11 = 0 (tstep counter)
.tstep_loop:
    cmpq %rdi, %r11
    jge .end_tsteps
    
    # Inner loop 1: Update B from A
    movq $1, %r8           # i = 1
.loop_i1:
    cmpq %r12, %r8
    jge .end_loop_i1
    
    movq $1, %r9           # j = 1
.loop_j1:
    cmpq %r12, %r9
    jge .end_loop_j1
    
    # Calculate index: rax = i*n + j
    movq %r8, %rax
    imulq %r10, %rax
    addq %r9, %rax
    
    # Load 5 values from A
    movsd (%rdx,%rax,8), %xmm0        # A[i*n+j]
    movsd -8(%rdx,%rax,8), %xmm1      # A[i*n+j-1]
    movsd 8(%rdx,%rax,8), %xmm2       # A[i*n+j+1]
    
    # A[(i+1)*n+j]
    movq %r8, %rbx
    incq %rbx
    imulq %r10, %rbx
    addq %r9, %rbx
    movsd (%rdx,%rbx,8), %xmm3
    
    # A[(i-1)*n+j]
    movq %r8, %rbx
    decq %rbx
    imulq %r10, %rbx
    addq %r9, %rbx
    movsd (%rdx,%rbx,8), %xmm4
    
    # Sum all 5 values
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    
    # Multiply by 0.2
    mulsd %xmm7, %xmm0
    
    # Store in B[i*n+j]
    movq %r8, %rax
    imulq %r10, %rax
    addq %r9, %rax
    movsd %xmm0, (%rcx,%rax,8)
    
    incq %r9
    jmp .loop_j1
    
.end_loop_j1:
    incq %r8
    jmp .loop_i1
    
.end_loop_i1:
    
    # Inner loop 2: Update A from B
    movq $1, %r8
.loop_i2:
    cmpq %r12, %r8
    jge .end_loop_i2
    
    movq $1, %r9
.loop_j2:
    cmpq %r12, %r9
    jge .end_loop_j2
    
    # Calculate index: rax = i*n + j
    movq %r8, %rax
    imulq %r10, %rax
    addq %r9, %rax
    
    # Load 5 values from B
    movsd (%rcx,%rax,8), %xmm0
    movsd -8(%rcx,%rax,8), %xmm1
    movsd 8(%rcx,%rax,8), %xmm2
    
    # B[(i+1)*n+j]
    movq %r8, %rbx
    incq %rbx
    imulq %r10, %rbx
    addq %r9, %rbx
    movsd (%rcx,%rbx,8), %xmm3
    
    # B[(i-1)*n+j]
    movq %r8, %rbx
    decq %rbx
    imulq %r10, %rbx
    addq %r9, %rbx
    movsd (%rcx,%rbx,8), %xmm4
    
    # Sum all 5 values
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    
    # Multiply by 0.2
    mulsd %xmm7, %xmm0
    
    # Store in A[i*n+j]
    movq %r8, %rax
    imulq %r10, %rax
    addq %r9, %rax
    movsd %xmm0, (%rdx,%rax,8)
    
    incq %r9
    jmp .loop_j2
    
.end_loop_j2:
    incq %r8
    jmp .loop_i2
    
.end_loop_i2:
    
    incq %r11
    jmp .tstep_loop
    
.end_tsteps:
    popq %r12
    popq %rbx
    popq %rbp
    retq

.section .rodata
.align 8
const_02:
    .double 0.2
