.global jacobi2d
.text

jacobi2d:
    # Arguments:
    # rdi = tsteps (long)
    # rsi = n (long)
    # rdx = A (double*)
    # rcx = B (double*)
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    
    testq %rdi, %rdi
    jle .exit
    
    cmpq $3, %rsi
    jl .exit
    
    movq %rsi, %r10
    subq $2, %r10
    
.tstep_loop:
    movq $1, %r8
    
.i_loop_b:
    cmpq %r10, %r8
    jge .compute_a
    
    movq $1, %r9
    
.j_loop_b:
    cmpq %r10, %r9
    jge .next_i_b
    
    # Base index: i*n + j
    movq %r8, %r12
    imulq %rsi, %r12
    addq %r9, %r12
    
    # Load A[i,j]
    movsd (%rdx, %r12, 8), %xmm0
    
    # Add A[i,j-1] (index i*n + j - 1)
    movsd -8(%rdx, %r12, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add A[i,j+1] (index i*n + j + 1)
    movsd 8(%rdx, %r12, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add A[i-1,j] (index (i-1)*n + j = i*n + j - n)
    movq %r12, %r13
    subq %rsi, %r13
    movsd (%rdx, %r13, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add A[i+1,j] (index (i+1)*n + j = i*n + j + n)
    movq %r12, %r13
    addq %rsi, %r13
    movsd (%rdx, %r13, 8), %xmm1
    addsd %xmm1, %xmm0
    
    mulsd .coeff(%rip), %xmm0
    movsd %xmm0, (%rcx, %r12, 8)
    
    incq %r9
    jmp .j_loop_b
    
.next_i_b:
    incq %r8
    jmp .i_loop_b
    
.compute_a:
    movq $1, %r8
    
.i_loop_a:
    cmpq %r10, %r8
    jge .next_tstep
    
    movq $1, %r9
    
.j_loop_a:
    cmpq %r10, %r9
    jge .next_i_a
    
    movq %r8, %r12
    imulq %rsi, %r12
    addq %r9, %r12
    
    movsd (%rcx, %r12, 8), %xmm0
    
    movsd -8(%rcx, %r12, 8), %xmm1
    addsd %xmm1, %xmm0
    
    movsd 8(%rcx, %r12, 8), %xmm1
    addsd %xmm1, %xmm0
    
    movq %r12, %r13
    subq %rsi, %r13
    movsd (%rcx, %r13, 8), %xmm1
    addsd %xmm1, %xmm0
    
    movq %r12, %r13
    addq %rsi, %r13
    movsd (%rcx, %r13, 8), %xmm1
    addsd %xmm1, %xmm0
    
    mulsd .coeff(%rip), %xmm0
    movsd %xmm0, (%rdx, %r12, 8)
    
    incq %r9
    jmp .j_loop_a
    
.next_i_a:
    incq %r8
    jmp .i_loop_a
    
.next_tstep:
    decq %rdi
    jnz .tstep_loop
    
.exit:
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.coeff:
    .double 0.2
