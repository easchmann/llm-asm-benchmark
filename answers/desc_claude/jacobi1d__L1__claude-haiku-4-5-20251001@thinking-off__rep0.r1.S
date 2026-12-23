.globl jacobi1d
.text

jacobi1d:
    # Arguments (System V calling convention):
    # rdi = tsteps
    # rsi = n
    # rdx = A (pointer to array)
    # rcx = B (pointer to array)
    
    # Handle edge case: tsteps < 1
    test %rdi, %rdi
    jle .Ldone
    
    push %rbp
    mov %rsp, %rbp
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    
    mov %rdi, %r12        # r12 = tsteps
    mov %rsi, %r13        # r13 = n
    mov %rdx, %rbx        # rbx = A
    # rcx already has B
    
.Ltstep_loop:
    # First inner loop: B[i] <- (A[i-1] + A[i] + A[i+1]) / 3
    # for i from 1 to n-2
    mov $1, %r8           # i = 1
    
.Lfirst_loop:
    # Check if i > n-2, i.e., i >= n-1
    cmp %r13, %r8
    jge .Lfirst_loop_end
    
    # Load A[i-1]
    mov %r8, %r9
    sub $1, %r9
    movsd (%rbx,%r9,8), %xmm0
    
    # Load A[i]
    movsd (%rbx,%r8,8), %xmm1
    
    # Load A[i+1]
    mov %r8, %r9
    add $1, %r9
    movsd (%rbx,%r9,8), %xmm2
    
    # Add: A[i-1] + A[i] + A[i+1]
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
    # for i from 1 to n-2
    mov $1, %r8           # i = 1
    
.Lsecond_loop:
    # Check if i > n-2, i.e., i >= n-1
    cmp %r13, %r8
    jge .Lsecond_loop_end
    
    # Load B[i-1]
    mov %r8, %r9
    sub $1, %r9
    movsd (%rcx,%r9,8), %xmm0
    
    # Load B[i]
    movsd (%rcx,%r8,8), %xmm1
    
    # Load B[i+1]
    mov %r8, %r9
    add $1, %r9
    movsd (%rcx,%r9,8), %xmm2
    
    # Add: B[i-1] + B[i] + B[i+1]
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
