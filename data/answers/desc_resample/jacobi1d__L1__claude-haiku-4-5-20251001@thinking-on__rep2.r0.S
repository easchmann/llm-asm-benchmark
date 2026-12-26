.globl jacobi1d
.text
jacobi1d:
    # System V x86-64 ABI parameters:
    # %rdi = tsteps (long)
    # %rsi = n (long)
    # %rdx = A (double *)
    # %rcx = B (double *)
    
    # Quick exit for invalid inputs
    testq %rdi, %rdi
    jle .exit
    cmpq $2, %rsi
    jle .exit
    
    # Set up stack frame and save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    
    # Store parameters in callee-saved registers
    movq %rdi, %r12        # %r12 = tsteps
    movq %rsi, %r13        # %r13 = n
    movq %rdx, %rbx        # %rbx = A
    movq %rcx, %r8         # %r8 = B
    leaq -1(%r13), %r14    # %r14 = n - 1 (loop limit for i < n-1)
    
    # Main loop over time steps
    xorq %r9, %r9          # %r9 = time step counter
    
.time_step_loop:
    cmpq %r12, %r9
    jge .cleanup
    
    # Phase 1: Compute B[i] from A for i in [1, n-2]
    movq $1, %r10          # %r10 = i
    
.loop_phase1:
    cmpq %r14, %r10
    jge .phase2
    
    # Compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    
    # Load A[i-1]
    movq %r10, %rax
    decq %rax
    movsd (%rbx,%rax,8), %xmm0
    
    # Add A[i]
    movsd (%rbx,%r10,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add A[i+1]
    movq %r10, %rax
    incq %rax
    movsd (%rbx,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Divide by 3
    movsd .three(%rip), %xmm2
    divsd %xmm2, %xmm0
    
    # Store result in B[i]
    movsd %xmm0, (%r8,%r10,8)
    
    incq %r10
    jmp .loop_phase1
    
.phase2:
    # Phase 2: Compute A[i] from B for i in [1, n-2]
    movq $1, %r10          # %r10 = i
    
.loop_phase2:
    cmpq %r14, %r10
    jge .next_timestep
    
    # Load B[i-1]
    movq %r10, %rax
    decq %rax
    movsd (%r8,%rax,8), %xmm0
    
    # Add B[i]
    movsd (%r8,%r10,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add B[i+1]
    movq %r10, %rax
    incq %rax
    movsd (%r8,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Divide by 3
    movsd .three(%rip), %xmm2
    divsd %xmm2, %xmm0
    
    # Store result in A[i]
    movsd %xmm0, (%rbx,%r10,8)
    
    incq %r10
    jmp .loop_phase2
    
.next_timestep:
    incq %r9
    jmp .time_step_loop
    
.cleanup:
    # Restore registers and return
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    
.exit:
    ret

.section .rodata
.align 8
.three:
    .double 3.0
