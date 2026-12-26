.globl jacobi1d
jacobi1d:
    push %rbp
    mov %rsp, %rbp
    
    # rdi = tsteps
    # rsi = n
    # rdx = A (pointer to array)
    # rcx = B (pointer to array)
    
    # Save callee-saved registers
    push %r12
    push %r13
    push %r14
    
    # Check if tsteps <= 0
    test %rdi, %rdi
    jz .Ldone
    
    # Check if n < 3
    cmp $3, %rsi
    jl .Ldone
    
    # Load the constant 3.0 for division
    movsd .Lconst_three(%rip), %xmm15
    
    # r12 = tsteps, r13 = n, r14 = n-1
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rsi, %r14
    dec %r14
    
.Ltstep_loop:
    # First inner loop: Update B from A
    mov $1, %rax  # i = 1
    
.Lb_loop:
    # Check loop condition: i < n-1 (equivalently i <= n-2)
    cmp %r14, %rax
    jge .Lb_loop_end
    
    # Compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    mov %rax, %r9
    dec %r9           # r9 = i-1
    mov %rax, %r10
    inc %r10          # r10 = i+1
    
    # Load A[i-1], A[i], A[i+1]
    movsd (%rdx,%r9,8), %xmm0   # A[i-1]
    movsd (%rdx,%rax,8), %xmm1  # A[i]
    movsd (%rdx,%r10,8), %xmm2  # A[i+1]
    
    # Sum them: xmm0 = A[i-1] + A[i] + A[i+1]
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3
    divsd %xmm15, %xmm0
    
    # Store in B[i]
    movsd %xmm0, (%rcx,%rax,8)
    
    # Next iteration
    inc %rax
    jmp .Lb_loop
    
.Lb_loop_end:
    # Second inner loop: Update A from B
    mov $1, %rax  # i = 1
    
.La_loop:
    # Check loop condition: i < n-1 (equivalently i <= n-2)
    cmp %r14, %rax
    jge .La_loop_end
    
    # Compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    mov %rax, %r9
    dec %r9           # r9 = i-1
    mov %rax, %r10
    inc %r10          # r10 = i+1
    
    # Load B[i-1], B[i], B[i+1]
    movsd (%rcx,%r9,8), %xmm0   # B[i-1]
    movsd (%rcx,%rax,8), %xmm1  # B[i]
    movsd (%rcx,%r10,8), %xmm2  # B[i+1]
    
    # Sum them: xmm0 = B[i-1] + B[i] + B[i+1]
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3
    divsd %xmm15, %xmm0
    
    # Store in A[i]
    movsd %xmm0, (%rdx,%rax,8)
    
    # Next iteration
    inc %rax
    jmp .La_loop
    
.La_loop_end:
    # Decrement timestep counter and check if we need another iteration
    dec %r12
    jnz .Ltstep_loop
    
.Ldone:
    # Restore callee-saved registers
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret

.section .rodata
.align 8
.Lconst_three:
    .double 3.0
