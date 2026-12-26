.globl jacobi1d
.text

jacobi1d:
    # Arguments (System V AMD64 ABI):
    # rdi = tsteps (number of time steps)
    # rsi = n (array size)
    # rdx = A (pointer to array A)
    # rcx = B (pointer to array B)
    
    # Check if tsteps <= 0 or n < 3
    cmp $0, %rdi
    jle .L_done
    cmp $3, %rsi
    jl .L_done
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    
    mov %rdi, %r12        # r12 = tsteps
    mov %rsi, %r13        # r13 = n
    mov %rdx, %r14        # r14 = A
    mov %rcx, %rbx        # rbx = B
    
.L_tstep_loop:
    # First phase: B[i] <- (A[i-1] + A[i] + A[i+1]) / 3
    # for i from 1 to n-2
    
    mov $1, %rax          # rax = i = 1
    
.L_phase1_loop:
    cmp %r13, %rax
    jge .L_phase1_done
    sub $1, %r13
    cmp %rax, %r13
    add $1, %r13
    jle .L_phase1_done
    
    # Load A[i-1], A[i], A[i+1]
    mov %rax, %r8
    sub $1, %r8           # r8 = i-1
    imul $8, %r8
    movsd (%r14,%r8), %xmm0    # xmm0 = A[i-1]
    
    mov %rax, %r8
    imul $8, %r8
    movsd (%r14,%r8), %xmm1    # xmm1 = A[i]
    
    mov %rax, %r8
    add $1, %r8           # r8 = i+1
    imul $8, %r8
    movsd (%r14,%r8), %xmm2    # xmm2 = A[i+1]
    
    # Sum: xmm0 = A[i-1] + A[i] + A[i+1]
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3.0
    movsd .L_three(%rip), %xmm3
    divsd %xmm3, %xmm0
    
    # Store to B[i]
    mov %rax, %r8
    imul $8, %r8
    movsd %xmm0, (%rbx,%r8)
    
    inc %rax
    jmp .L_phase1_loop
    
.L_phase1_done:
    # Second phase: A[i] <- (B[i-1] + B[i] + B[i+1]) / 3
    # for i from 1 to n-2
    
    mov $1, %rax          # rax = i = 1
    
.L_phase2_loop:
    cmp %r13, %rax
    jge .L_phase2_done
    mov %r13, %r8
    sub $1, %r8
    cmp %rax, %r8
    jl .L_phase2_done
    
    # Load B[i-1], B[i], B[i+1]
    mov %rax, %r8
    sub $1, %r8           # r8 = i-1
    imul $8, %r8
    movsd (%rbx,%r8), %xmm0    # xmm0 = B[i-1]
    
    mov %rax, %r8
    imul $8, %r8
    movsd (%rbx,%r8), %xmm1    # xmm1 = B[i]
    
    mov %rax, %r8
    add $1, %r8           # r8 = i+1
    imul $8, %r8
    movsd (%rbx,%r8), %xmm2    # xmm2 = B[i+1]
    
    # Sum: xmm0 = B[i-1] + B[i] + B[i+1]
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3.0
    movsd .L_three(%rip), %xmm3
    divsd %xmm3, %xmm0
    
    # Store to A[i]
    mov %rax, %r8
    imul $8, %r8
    movsd %xmm0, (%r14,%r8)
    
    inc %rax
    jmp .L_phase2_loop
    
.L_phase2_done:
    dec %r12
    jg .L_tstep_loop
    
    # Restore callee-saved registers
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
.L_done:
    ret

.data
.L_three:
    .double 3.0
