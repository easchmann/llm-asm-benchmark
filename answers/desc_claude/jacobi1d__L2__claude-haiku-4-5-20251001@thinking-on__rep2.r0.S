.globl jacobi1d
jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    
    # r12 = A, r13 = B, r14 = n
    mov %rdx, %r12
    mov %rcx, %r13
    mov %rsi, %r14
    
    # Load 1/3 constant into xmm7
    movsd one_third(%rip), %xmm7
    
    # rbx = timestep counter
    xor %rbx, %rbx
    
.Ltimestep_loop:
    # Check if we've done all timesteps
    cmp %rdi, %rbx
    jge .Ltimestep_done
    
    # Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1 to n-2
    mov $1, %r8         # i = 1
    mov %r14, %r9
    sub $1, %r9         # r9 = n - 1 (upper bound, exclusive)
    
.Lphase1_loop:
    # while i < n-1
    cmp %r9, %r8
    jge .Lphase1_done
    
    # Load A[i-1], A[i], A[i+1]
    movsd -8(%r12,%r8,8), %xmm0    # xmm0 = A[i-1]
    movsd 0(%r12,%r8,8), %xmm1     # xmm1 = A[i]
    movsd 8(%r12,%r8,8), %xmm2     # xmm2 = A[i+1]
    
    # Compute (A[i-1] + A[i] + A[i+1]) / 3
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd %xmm7, %xmm0
    
    # Store B[i]
    movsd %xmm0, 0(%r13,%r8,8)
    
    inc %r8
    jmp .Lphase1_loop
    
.Lphase1_done:
    # Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1 to n-2
    mov $1, %r8         # i = 1
    
.Lphase2_loop:
    # while i < n-1
    cmp %r9, %r8
    jge .Lphase2_done
    
    # Load B[i-1], B[i], B[i+1]
    movsd -8(%r13,%r8,8), %xmm0    # xmm0 = B[i-1]
    movsd 0(%r13,%r8,8), %xmm1     # xmm1 = B[i]
    movsd 8(%r13,%r8,8), %xmm2     # xmm2 = B[i+1]
    
    # Compute (B[i-1] + B[i] + B[i+1]) / 3
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd %xmm7, %xmm0
    
    # Store A[i]
    movsd %xmm0, 0(%r12,%r8,8)
    
    inc %r8
    jmp .Lphase2_loop
    
.Lphase2_done:
    inc %rbx
    jmp .Ltimestep_loop
    
.Ltimestep_done:
    # Restore callee-saved registers
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
one_third: .double 0.3333333333333333
