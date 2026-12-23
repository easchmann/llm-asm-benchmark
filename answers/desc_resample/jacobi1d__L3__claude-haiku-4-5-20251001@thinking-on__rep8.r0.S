.globl jacobi1d
jacobi1d:
    # Arguments in System V calling convention:
    # rdi = tsteps (number of time steps)
    # rsi = n (size of arrays)
    # rdx = A (pointer to array A)
    # rcx = B (pointer to array B)
    
    # Exit if tsteps <= 0
    cmpq $0, %rdi
    jle .done
    
    # Exit if n < 3 (no interior elements to process)
    cmpq $3, %rsi
    jl .done
    
    # Save callee-saved registers we'll use
    pushq %r12
    pushq %r13
    
    # Store parameters in callee-saved registers
    movq %rdi, %r12        # r12 = tsteps
    movq %rsi, %r13        # r13 = n
    
    # Load constant 3.0 into xmm2 for reuse in divisions
    movsd three(%rip), %xmm2
    
.time_loop:
    # === First phase: Update B from A ===
    movq $1, %r10          # r10 = loop index starting at 1
    
.update_B_loop:
    # Compute upper bound: n - 1
    leaq -1(%r13), %r11
    cmpq %r11, %r10
    jge .update_A_start
    
    # Compute: B[r10] = (A[r10-1] + A[r10] + A[r10+1]) / 3
    movsd -8(%rdx,%r10,8), %xmm0   # Load A[r10-1]
    addsd (%rdx,%r10,8), %xmm0      # Add A[r10]
    addsd 8(%rdx,%r10,8), %xmm0     # Add A[r10+1]
    divsd %xmm2, %xmm0              # Divide by 3
    movsd %xmm0, (%rcx,%r10,8)      # Store to B[r10]
    
    incq %r10
    jmp .update_B_loop

.update_A_start:
    # === Second phase: Update A from B ===
    movq $1, %r10          # r10 = loop index starting at 1
    
.update_A_loop:
    # Compute upper bound: n - 1
    leaq -1(%r13), %r11
    cmpq %r11, %r10
    jge .time_step_done
    
    # Compute: A[r10] = (B[r10-1] + B[r10] + B[r10+1]) / 3
    movsd -8(%rcx,%r10,8), %xmm0   # Load B[r10-1]
    addsd (%rcx,%r10,8), %xmm0      # Add B[r10]
    addsd 8(%rcx,%r10,8), %xmm0     # Add B[r10+1]
    divsd %xmm2, %xmm0              # Divide by 3
    movsd %xmm0, (%rdx,%r10,8)      # Store to A[r10]
    
    incq %r10
    jmp .update_A_loop

.time_step_done:
    # Decrement time step counter and loop if not done
    decq %r12
    cmpq $0, %r12
    jg .time_loop

    # Restore callee-saved registers
    popq %r13
    popq %r12

.done:
    ret

# Read-only data section
.section .rodata
.align 8
three: .double 3.0
