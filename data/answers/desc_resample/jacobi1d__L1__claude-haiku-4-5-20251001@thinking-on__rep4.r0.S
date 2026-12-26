.globl jacobi1d
jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = A (pointer)
    # rcx = B (pointer)
    
    # Check tsteps > 0
    cmp $0, %rdi
    jle .done
    
    # Check n >= 3
    cmp $3, %rsi
    jl .done
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    
    # Set up registers
    mov %rdi, %r12        # r12 = tsteps
    mov %rsi, %r13        # r13 = n
    mov %rdx, %rbx        # rbx = A
    mov %rcx, %r8         # r8 = B
    mov %r13, %r14
    dec %r14              # r14 = n - 1
    
    # Outer loop: repeat tsteps times
.tstep_loop:
    test %r12, %r12
    jz .outer_done
    dec %r12
    
    # Loop 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i in [1, n-2]
    mov $1, %r9           # r9 = i
    
.loop1:
    cmp %r14, %r9         # if i >= n-1, done
    jge .loop1_done
    
    # Calculate indices: i-1, i, i+1
    mov %r9, %r10
    dec %r10              # r10 = i-1
    mov %r9, %r11
    inc %r11              # r11 = i+1
    
    # Load A[i-1], A[i], A[i+1]
    movsd (%rbx,%r10,8), %xmm0
    movsd (%rbx,%r9,8), %xmm1
    movsd (%rbx,%r11,8), %xmm2
    
    # Compute (A[i-1] + A[i] + A[i+1]) / 3
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    movsd .div3(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    # Store B[i]
    movsd %xmm0, (%r8,%r9,8)
    
    inc %r9
    jmp .loop1
    
.loop1_done:
    # Loop 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i in [1, n-2]
    mov $1, %r9           # r9 = i
    
.loop2:
    cmp %r14, %r9         # if i >= n-1, done
    jge .loop2_done
    
    # Calculate indices: i-1, i, i+1
    mov %r9, %r10
    dec %r10              # r10 = i-1
    mov %r9, %r11
    inc %r11              # r11 = i+1
    
    # Load B[i-1], B[i], B[i+1]
    movsd (%r8,%r10,8), %xmm0
    movsd (%r8,%r9,8), %xmm1
    movsd (%r8,%r11,8), %xmm2
    
    # Compute (B[i-1] + B[i] + B[i+1]) / 3
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    movsd .div3(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    # Store A[i]
    movsd %xmm0, (%rbx,%r9,8)
    
    inc %r9
    jmp .loop2
    
.loop2_done:
    jmp .tstep_loop
    
.outer_done:
    # Restore callee-saved registers
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
.done:
    ret

.section .rodata
.div3:
    .double 3.0
