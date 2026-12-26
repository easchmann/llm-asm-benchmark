.globl jacobi2d
.p2align 4

jacobi2d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = *A
    # rcx = *B
    
    # Check if tsteps <= 0 or n <= 2
    cmpq $0, %rdi
    jle .ret
    cmpq $2, %rsi
    jle .ret
    
    # Save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    subq $8, %rsp
    
    # r12 = tsteps
    # r13 = n
    # r14 = A
    # rbx = B
    movq %rdi, %r12
    movq %rsi, %r13
    movq %rdx, %r14
    movq %rcx, %rbx
    
    # Load 0.2 constant into xmm15
    movsd .const_0p2(%rip), %xmm15
    
.time_loop:
    # Inner loops: update B from A
    movq $1, %r8               # i = 1
    
.i_loop_b:
    cmpq %r13, %r8
    jge .loop_a
    
    movq $1, %r9               # j = 1
    
.j_loop_b:
    cmpq %r13, %r9
    jge .i_loop_b_next
    
    # Calculate index: i * n + j
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    
    # Load A values and compute stencil sum
    movsd (%r14, %rax, 8), %xmm0         # A[i*n+j] (center)
    
    # Left: A[i*n+j-1]
    movsd -8(%r14, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Right: A[i*n+j+1]
    movsd 8(%r14, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Down: A[(i+1)*n+j]
    movq %rax, %r10
    addq %r13, %r10
    movsd (%r14, %r10, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Up: A[(i-1)*n+j]
    movq %rax, %r10
    subq %r13, %r10
    movsd (%r14, %r10, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2
    mulsd %xmm15, %xmm0
    
    # Store in B[i*n+j]
    movsd %xmm0, (%rbx, %rax, 8)
    
    incq %r9
    jmp .j_loop_b
    
.i_loop_b_next:
    incq %r8
    jmp .i_loop_b
    
.loop_a:
    # Now update A from B
    movq $1, %r8               # i = 1
    
.i_loop_a:
    cmpq %r13, %r8
    jge .time_loop_next
    
    movq $1, %r9               # j = 1
    
.j_loop_a:
    cmpq %r13, %r9
    jge .i_loop_a_next
    
    # Calculate index: i * n + j
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    
    # Load B values and compute stencil sum
    movsd (%rbx, %rax, 8), %xmm0         # B[i*n+j] (center)
    
    # Left: B[i*n+j-1]
    movsd -8(%rbx, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Right: B[i*n+j+1]
    movsd 8(%rbx, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Down: B[(i+1)*n+j]
    movq %rax, %r10
    addq %r13, %r10
    movsd (%rbx, %r10, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Up: B[(i-1)*n+j]
    movq %rax, %r10
    subq %r13, %r10
    movsd (%rbx, %r10, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2
    mulsd %xmm15, %xmm0
    
    # Store in A[i*n+j]
    movsd %xmm0, (%r14, %rax, 8)
    
    incq %r9
    jmp .j_loop_a
    
.i_loop_a_next:
    incq %r8
    jmp .i_loop_a
    
.time_loop_next:
    decq %r12
    jnz .time_loop
    
    # Restore callee-saved registers
    addq $8, %rsp
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    
.ret:
    ret

.section .rodata
.align 8
.const_0p2:
    .double 0.2
