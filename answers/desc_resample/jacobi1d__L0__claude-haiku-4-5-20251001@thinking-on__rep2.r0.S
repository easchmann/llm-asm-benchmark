.globl jacobi1d
jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Check if tsteps <= 0 or n < 3
    cmp $0, %rdi
    jle .done
    cmp $3, %rsi
    jl .done
    
    # Save callee-saved registers
    push %r12
    push %r13
    push %r14
    
    # r12 = A, r13 = B, r14 = n - 1
    mov %rdx, %r12
    mov %rcx, %r13
    mov %rsi, %r14
    dec %r14            # r14 = n - 1
    
    # Load the constant 3.0 into xmm7
    movsd .LC0(%rip), %xmm7
    
    # Outer loop: for t in 0..tsteps-1
    xor %r8, %r8        # t = 0
    
.loop_t:
    cmp %rdi, %r8
    jge .exit_t
    
    # First inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    # for (i = 1; i < n - 1; i++)
    mov $1, %r9         # i = 1
    
.loop_i1:
    cmp %r14, %r9
    jge .loop_i2_start
    
    # Load A[i-1], A[i], A[i+1] using scaled indexing
    movsd -8(%r12,%r9,8), %xmm0   # A[i-1]
    movsd (%r12,%r9,8), %xmm1     # A[i]
    movsd 8(%r12,%r9,8), %xmm2    # A[i+1]
    
    # Add them: xmm0 = A[i-1] + A[i] + A[i+1]
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3.0
    divsd %xmm7, %xmm0
    
    # Store to B[i]
    movsd %xmm0, (%r13,%r9,8)
    
    inc %r9
    jmp .loop_i1
    
.loop_i2_start:
    # Second inner loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    # for (i = 1; i < n - 1; i++)
    mov $1, %r9         # i = 1
    
.loop_i2:
    cmp %r14, %r9
    jge .loop_t_next
    
    # Load B[i-1], B[i], B[i+1] using scaled indexing
    movsd -8(%r13,%r9,8), %xmm0   # B[i-1]
    movsd (%r13,%r9,8), %xmm1     # B[i]
    movsd 8(%r13,%r9,8), %xmm2    # B[i+1]
    
    # Add them: xmm0 = B[i-1] + B[i] + B[i+1]
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3.0
    divsd %xmm7, %xmm0
    
    # Store to A[i]
    movsd %xmm0, (%r12,%r9,8)
    
    inc %r9
    jmp .loop_i2
    
.loop_t_next:
    inc %r8
    jmp .loop_t
    
.exit_t:
    # Restore callee-saved registers
    pop %r14
    pop %r13
    pop %r12
    
.done:
    ret

.data
.LC0:
    .double 3.0
