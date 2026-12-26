.globl jacobi1d
.text

jacobi1d:
    # Arguments (System V AMD64 ABI):
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    cmp $0, %rdi
    jle .L_done
    cmp $3, %rsi
    jl .L_done
    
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
    # Loop from i=1 to i=n-2 (inclusive)
    
    mov $1, %rax          # rax = i
    
.L_phase1_loop:
    # Check if i > n-2, which is i >= n-1
    mov %r13, %r8
    sub $1, %r8           # r8 = n-1
    cmp %r8, %rax
    jg .L_phase1_done
    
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
    
    # Sum and divide by 3
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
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
    # Loop from i=1 to i=n-2 (inclusive)
    
    mov $1, %rax          # rax = i
    
.L_phase2_loop:
    # Check if i > n-2, which is i >= n-1
    mov %r13, %r8
    sub $1, %r8           # r8 = n-1
    cmp %r8, %rax
    jg .L_phase2_done
    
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
    
    # Sum and divide by 3
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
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
    
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
.L_done:
    ret

.data
.L_three:
    .double 3.0
