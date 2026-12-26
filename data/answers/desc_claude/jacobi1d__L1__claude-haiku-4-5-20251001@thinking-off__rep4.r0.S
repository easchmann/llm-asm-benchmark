.globl jacobi1d
.align 16
jacobi1d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = *A
    # rcx = *B
    
    cmp $0, %rdi
    jle .Lend
    
    cmp $3, %rsi
    jl .Lend
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    
    mov %rdi, %r12        # r12 = tsteps
    mov %rsi, %r13        # r13 = n
    mov %rdx, %r14        # r14 = *A
    mov %rcx, %rbx        # rbx = *B
    
    movsd .Lone_third(%rip), %xmm3  # xmm3 = 1/3
    
.Ltstep_loop:
    # First loop: B[i] <- (A[i-1] + A[i] + A[i+1]) / 3 for i in [1, n-2]
    
    mov $1, %r8           # i = 1
    
.Lfirst_loop:
    lea -2(%r13), %r9     # n-2
    cmp %r9, %r8
    jg .Lfirst_loop_end
    
    # Load A[i-1], A[i], A[i+1]
    lea -1(%r8), %r9      # i-1
    movsd (%r14,%r9,8), %xmm0    # A[i-1]
    movsd (%r14,%r8,8), %xmm1    # A[i]
    lea 1(%r8), %r9       # i+1
    movsd (%r14,%r9,8), %xmm2    # A[i+1]
    
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd %xmm3, %xmm0
    
    # Store to B[i]
    movsd %xmm0, (%rbx,%r8,8)
    
    inc %r8
    jmp .Lfirst_loop
    
.Lfirst_loop_end:
    # Second loop: A[i] <- (B[i-1] + B[i] + B[i+1]) / 3 for i in [1, n-2]
    
    mov $1, %r8           # i = 1
    
.Lsecond_loop:
    lea -2(%r13), %r9     # n-2
    cmp %r9, %r8
    jg .Lsecond_loop_end
    
    # Load B[i-1], B[i], B[i+1]
    lea -1(%r8), %r9      # i-1
    movsd (%rbx,%r9,8), %xmm0    # B[i-1]
    movsd (%rbx,%r8,8), %xmm1    # B[i]
    lea 1(%r8), %r9       # i+1
    movsd (%rbx,%r9,8), %xmm2    # B[i+1]
    
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd %xmm3, %xmm0
    
    # Store to A[i]
    movsd %xmm0, (%r14,%r8,8)
    
    inc %r8
    jmp .Lsecond_loop
    
.Lsecond_loop_end:
    dec %r12
    jg .Ltstep_loop
    
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    
.Lend:
    ret

.section .rodata
.align 8
.Lone_third:
    .double 0.3333333333333333
