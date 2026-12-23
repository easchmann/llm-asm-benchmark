.globl jacobi1d
.type jacobi1d, @function
.text

jacobi1d:
    # Arguments:
    # rdi = tsteps (long)
    # rsi = n (long)
    # rdx = A (double *)
    # rcx = B (double *)
    
    # Early exit if tsteps <= 0 or n < 3
    test %rdi, %rdi
    jle .done
    cmp $3, %rsi
    jl .done
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    
    # Setup registers:
    # r12 = A (array pointer)
    # r13 = B (array pointer)
    # rbx = tsteps counter
    # r14 = n - 1 (loop bound for interior points)
    mov %rdx, %r12
    mov %rcx, %r13
    mov %rdi, %rbx
    lea -1(%rsi), %r14
    
    # Precompute 3.0 in xmm15
    movl $3, %eax
    cvtsi2sd %eax, %xmm15
    
.timestep_loop:
    # Phase 1: Compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i in [1, n-2]
    mov $1, %r8  # i = 1
    
.B_loop:
    cmp %r8, %r14
    jle .B_done
    
    # Load A[i-1], A[i], A[i+1] and sum them
    movsd -8(%r12, %r8, 8), %xmm0   # A[i-1]
    addsd (%r12, %r8, 8), %xmm0     # + A[i]
    addsd 8(%r12, %r8, 8), %xmm0    # + A[i+1]
    
    # Divide by 3 and store in B[i]
    divsd %xmm15, %xmm0
    movsd %xmm0, (%r13, %r8, 8)
    
    inc %r8
    jmp .B_loop
    
.B_done:
    # Phase 2: Compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i in [1, n-2]
    mov $1, %r8  # i = 1
    
.A_loop:
    cmp %r8, %r14
    jle .A_done
    
    # Load B[i-1], B[i], B[i+1] and sum them
    movsd -8(%r13, %r8, 8), %xmm0   # B[i-1]
    addsd (%r13, %r8, 8), %xmm0     # + B[i]
    addsd 8(%r13, %r8, 8), %xmm0    # + B[i+1]
    
    # Divide by 3 and store in A[i]
    divsd %xmm15, %xmm0
    movsd %xmm0, (%r12, %r8, 8)
    
    inc %r8
    jmp .A_loop
    
.A_done:
    # Decrement timestep counter and loop if more steps remain
    dec %rbx
    jnz .timestep_loop
    
    # Restore callee-saved registers
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
.done:
    ret
