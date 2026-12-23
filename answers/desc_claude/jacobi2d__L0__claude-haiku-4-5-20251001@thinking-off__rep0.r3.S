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
    subq $16, %rsp
    
    # r12 = tsteps
    # r13 = n
    # rbx = A
    # r10 = B
    movq %rdi, %r12
    movq %rsi, %r13
    movq %rdx, %rbx
    movq %rcx, %r10
    
    # Load 0.2 constant into xmm7
    movsd .const_0p2(%rip), %xmm7
    
.time_loop:
    # Inner loops: update B from A
    movq $1, %r8               # i = 1
    
.i_loop_b:
    cmpq %r13, %r8
    jge .swap_arrays
    
    movq $1, %r9               # j = 1
    
.j_loop_b:
    cmpq %r13, %r9
    jge .i_loop_b_next
    
    # Calculate index: i * n + j
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    
    # Load center, left, right, down, up from A
    movsd (%rbx, %rax, 8), %xmm0         # A[i*n+j]
    movsd -8(%rbx, %rax, 8), %xmm1       # A[i*n+j-1]
    movsd 8(%rbx, %rax, 8), %xmm2        # A[i*n+j+1]
    
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    addq %r13, %rax
    movsd (%rbx, %rax, 8), %xmm3         # A[(i+1)*n+j]
    
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    subq %r13, %rax
    movsd (%rbx, %rax, 8), %xmm4         # A[(i-1)*n+j]
    
    # Sum = center + left + right + down + up
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    
    # Multiply by 0.2
    mulsd %xmm7, %xmm0
    
    # Store in B
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    movsd %xmm0, (%r10, %rax, 8)
    
    incq %r9
    jmp .j_loop_b
    
.i_loop_b_next:
    incq %r8
    jmp .i_loop_b
    
.swap_arrays:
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
    
    # Load center, left, right, down, up from B
    movsd (%r10, %rax, 8), %xmm0         # B[i*n+j]
    movsd -8(%r10, %rax, 8), %xmm1       # B[i*n+j-1]
    movsd 8(%r10, %rax, 8), %xmm2        # B[i*n+j+1]
    
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    addq %r13, %rax
    movsd (%r10, %rax, 8), %xmm3         # B[(i+1)*n+j]
    
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    subq %r13, %rax
    movsd (%r10, %rax, 8), %xmm4         # B[(i-1)*n+j]
    
    # Sum = center + left + right + down + up
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    
    # Multiply by 0.2
    mulsd %xmm7, %xmm0
    
    # Store in A
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    movsd %xmm0, (%rbx, %rax, 8)
    
    incq %r9
    jmp .j_loop_a
    
.i_loop_a_next:
    incq %r8
    jmp .i_loop_a
    
.time_loop_next:
    decq %r12
    jnz .time_loop
    
    # Restore callee-saved registers
    addq $16, %rsp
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
