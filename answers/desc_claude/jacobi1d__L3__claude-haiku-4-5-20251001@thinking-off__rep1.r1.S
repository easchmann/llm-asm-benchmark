.globl jacobi1d
.p2align 4
jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Check if tsteps <= 0 or n < 3
    cmp $0, %rdi
    jle .Lreturn
    cmp $3, %rsi
    jl .Lreturn
    
    # Save callee-saved registers
    push %r12
    push %r13
    push %r14
    push %r15
    
    # r12 = tsteps
    # r13 = n
    # r14 = A (rdx)
    # r15 = B (rcx)
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    
.Ltimestep_loop:
    # Update B from A
    # for i in 1..n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    mov $1, %r8        # i = 1
    mov %r13, %r9
    dec %r9             # r9 = n-1 (loop limit)
    
.Lupdate_B_loop:
    cmp %r9, %r8
    jge .Lupdate_B_done
    
    # Load A[i-1], A[i], A[i+1]
    mov %r8, %r10
    dec %r10
    movsd (%r14,%r10,8), %xmm0   # A[i-1]
    
    movsd (%r14,%r8,8), %xmm1   # A[i]
    
    mov %r8, %r10
    inc %r10
    movsd (%r14,%r10,8), %xmm2   # A[i+1]
    
    # Sum them up
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3.0
    movsd .Lthree_const(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    # Store in B[i]
    movsd %xmm0, (%r15,%r8,8)
    
    inc %r8
    jmp .Lupdate_B_loop
    
.Lupdate_B_done:
    # Update A from B
    # for i in 1..n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    mov $1, %r8        # i = 1
    mov %r13, %r9
    dec %r9             # r9 = n-1 (loop limit)
    
.Lupdate_A_loop:
    cmp %r9, %r8
    jge .Lupdate_A_done
    
    # Load B[i-1], B[i], B[i+1]
    mov %r8, %r10
    dec %r10
    movsd (%r15,%r10,8), %xmm0   # B[i-1]
    
    movsd (%r15,%r8,8), %xmm1   # B[i]
    
    mov %r8, %r10
    inc %r10
    movsd (%r15,%r10,8), %xmm2   # B[i+1]
    
    # Sum them up
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3.0
    movsd .Lthree_const(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    # Store in A[i]
    movsd %xmm0, (%r14,%r8,8)
    
    inc %r8
    jmp .Lupdate_A_loop
    
.Lupdate_A_done:
    dec %r12
    jnz .Ltimestep_loop
    
    # Restore registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    
.Lreturn:
    ret

.section .rodata
.p2align 8
.Lthree_const:
    .double 3.0
