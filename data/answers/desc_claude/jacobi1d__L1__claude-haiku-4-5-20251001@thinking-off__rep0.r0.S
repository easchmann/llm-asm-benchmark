.globl jacobi1d
.text

jacobi1d:
    # Arguments (System V calling convention):
    # rdi = tsteps
    # rsi = n
    # rdx = A (pointer to array)
    # rcx = B (pointer to array)
    
    # Handle edge case: n < 3
    cmp $3, %rsi
    jl .Ldone
    
    # Handle edge case: tsteps < 1
    test %rdi, %rdi
    jle .Ldone
    
    push %rbp
    mov %rsp, %rbp
    sub $0, %rsp
    
    # Save callee-saved registers if needed
    push %rbx
    push %r12
    push %r13
    
    mov %rdi, %r12        # r12 = tsteps
    mov %rsi, %r13        # r13 = n
    mov %rdx, %rbx        # rbx = A
    # rcx already has B
    
.Ltstep_loop:
    # First inner loop: B[i] <- (A[i-1] + A[i] + A[i+1]) / 3
    mov $1, %r8           # i = 1
    
.Lfirst_loop:
    cmp %r8, %r13
    jle .Lfirst_loop_end
    dec %r13
    cmp %r8, %r13
    inc %r13
    jle .Lfirst_loop_end
    
    # Load A[i-1], A[i], A[i+1]
    mov %r8, %r9
    dec %r9
    movsd (%rbx,%r9,8), %xmm0   # A[i-1]
    movsd (%rbx,%r8,8), %xmm1   # A[i]
    mov %r8, %r9
    inc %r9
    movsd (%rbx,%r9,8), %xmm2   # A[i+1]
    
    # Add them
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3
    movsd .Ldiv_by_three(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    # Store in B[i]
    movsd %xmm0, (%rcx,%r8,8)
    
    inc %r8
    jmp .Lfirst_loop
    
.Lfirst_loop_end:
    # Second inner loop: A[i] <- (B[i-1] + B[i] + B[i+1]) / 3
    mov $1, %r8           # i = 1
    
.Lsecond_loop:
    cmp %r8, %r13
    jle .Lsecond_loop_end
    mov %r13, %r9
    dec %r9
    cmp %r8, %r9
    jl .Lsecond_loop_end
    
    # Load B[i-1], B[i], B[i+1]
    mov %r8, %r9
    dec %r9
    movsd (%rcx,%r9,8), %xmm0   # B[i-1]
    movsd (%rcx,%r8,8), %xmm1   # B[i]
    mov %r8, %r9
    inc %r9
    movsd (%rcx,%r9,8), %xmm2   # B[i+1]
    
    # Add them
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3
    movsd .Ldiv_by_three(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    # Store in A[i]
    movsd %xmm0, (%rbx,%r8,8)
    
    inc %r8
    jmp .Lsecond_loop
    
.Lsecond_loop_end:
    dec %r12
    jnz .Ltstep_loop
    
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

.Ldone:
    ret

.section .rodata
.Ldiv_by_three:
    .double 3.0
