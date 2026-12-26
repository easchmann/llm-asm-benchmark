.globl jacobi1d
jacobi1d:
    # rdi = tsteps (long)
    # rsi = n (long)
    # rdx = A (double *)
    # rcx = B (double *)
    
    # Save callee-saved registers
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Store arguments in callee-saved registers
    mov %rdi, %r12  # r12 = tsteps
    mov %rsi, %r13  # r13 = n
    mov %rdx, %r14  # r14 = A
    mov %rcx, %rbx  # rbx = B
    
    # Precompute n - 1
    mov %r13, %r15
    dec %r15        # r15 = n - 1
    
    # Load 1/3.0 constant
    movsd .Lone_third(%rip), %xmm7
    
    # Outer loop: for (long t = 0; t < tsteps; t++)
    xor %r8, %r8    # r8 = t
    
.Ltstep_loop:
    cmp %r12, %r8
    jge .Lfunc_end
    
    # First inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    mov $1, %r9     # r9 = i
    
.Lfirst_inner_loop:
    cmp %r15, %r9
    jge .Lfirst_inner_done
    
    # Load A[i-1], A[i], A[i+1] and sum them
    movsd -8(%r14,%r9,8), %xmm0  # A[i-1]
    movsd (%r14,%r9,8), %xmm1    # A[i]
    addsd %xmm1, %xmm0
    movsd 8(%r14,%r9,8), %xmm1   # A[i+1]
    addsd %xmm1, %xmm0
    
    # Divide by 3.0 (multiply by 1/3.0)
    mulsd %xmm7, %xmm0
    
    # Store in B[i]
    movsd %xmm0, (%rbx,%r9,8)
    
    inc %r9
    jmp .Lfirst_inner_loop
    
.Lfirst_inner_done:
    # Second inner loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    mov $1, %r9     # r9 = i
    
.Lsecond_inner_loop:
    cmp %r15, %r9
    jge .Lsecond_inner_done
    
    # Load B[i-1], B[i], B[i+1] and sum them
    movsd -8(%rbx,%r9,8), %xmm0  # B[i-1]
    movsd (%rbx,%r9,8), %xmm1    # B[i]
    addsd %xmm1, %xmm0
    movsd 8(%rbx,%r9,8), %xmm1   # B[i+1]
    addsd %xmm1, %xmm0
    
    # Divide by 3.0 (multiply by 1/3.0)
    mulsd %xmm7, %xmm0
    
    # Store in A[i]
    movsd %xmm0, (%r14,%r9,8)
    
    inc %r9
    jmp .Lsecond_inner_loop
    
.Lsecond_inner_done:
    inc %r8
    jmp .Ltstep_loop
    
.Lfunc_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.Lone_third:
    .double 0.3333333333333333
