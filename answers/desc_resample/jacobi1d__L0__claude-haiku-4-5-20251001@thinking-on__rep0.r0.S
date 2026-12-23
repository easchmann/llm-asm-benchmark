.globl jacobi1d
jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    test %rdi, %rdi
    jle .done
    
    # Preload 3.0 in xmm15
    movsd .div3(%rip), %xmm15
    
    # Main time loop
.time_loop:
    # Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 for i in [1, n-2]
    mov $1, %rax  # i = 1
.phase1_loop:
    lea -1(%rsi), %r8  # r8 = n - 1
    cmp %r8, %rax      # if i >= n-1, done with phase 1
    jge .phase2_start
    
    # Load A[i-1], A[i], A[i+1]
    movsd -8(%rdx,%rax,8), %xmm0  # A[i-1]
    movsd 0(%rdx,%rax,8), %xmm1   # A[i]
    addsd 8(%rdx,%rax,8), %xmm1   # xmm1 = A[i] + A[i+1]
    addsd %xmm1, %xmm0            # xmm0 = A[i-1] + A[i] + A[i+1]
    
    # Divide by 3.0
    divsd %xmm15, %xmm0
    
    # Store to B[i]
    movsd %xmm0, 0(%rcx,%rax,8)
    
    inc %rax
    jmp .phase1_loop

.phase2_start:
    # Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 for i in [1, n-2]
    mov $1, %rax  # i = 1
.phase2_loop:
    lea -1(%rsi), %r8  # r8 = n - 1
    cmp %r8, %rax      # if i >= n-1, done with phase 2
    jge .time_loop_next
    
    # Load B[i-1], B[i], B[i+1]
    movsd -8(%rcx,%rax,8), %xmm0  # B[i-1]
    movsd 0(%rcx,%rax,8), %xmm1   # B[i]
    addsd 8(%rcx,%rax,8), %xmm1   # xmm1 = B[i] + B[i+1]
    addsd %xmm1, %xmm0            # xmm0 = B[i-1] + B[i] + B[i+1]
    
    # Divide by 3.0
    divsd %xmm15, %xmm0
    
    # Store to A[i]
    movsd %xmm0, 0(%rdx,%rax,8)
    
    inc %rax
    jmp .phase2_loop

.time_loop_next:
    dec %rdi
    jnz .time_loop

.done:
    ret

.section .rodata
.align 8
.div3:
    .double 3.0
