.globl jacobi1d
.type jacobi1d, @function

jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Check if tsteps <= 0
    testq %rdi, %rdi
    jle .Lreturn
    
    # Check if n <= 2 (can't process interior points)
    cmpq $3, %rsi
    jl .Lreturn
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    
    # r12 = A, r13 = B, rbx = n
    movq %rdx, %r12
    movq %rcx, %r13
    movq %rsi, %rbx
    
    # r14 = tsteps counter
    xorq %r14, %r14
    
.Ltstep_loop:
    cmpq %rdi, %r14
    jge .Ldone
    
    # ========== First loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ==========
    # i = 1
    movq $1, %rcx
    
.Lfirst_loop:
    # Loop while i < n - 1
    cmpq %rcx, %rbx
    jle .Lswap
    cmpq $1, %rbx
    jle .Lswap
    
    movq %rbx, %rax
    decq %rax
    cmpq %rcx, %rax
    jle .Lswap
    
    # Load A[i-1], A[i], A[i+1]
    movq %rcx, %rax
    decq %rax
    movsd (%r12, %rax, 8), %xmm0    # A[i-1]
    
    movsd (%r12, %rcx, 8), %xmm1    # A[i]
    
    movq %rcx, %rax
    incq %rax
    movsd (%r12, %rax, 8), %xmm2    # A[i+1]
    
    # Sum them: xmm0 = A[i-1] + A[i] + A[i+1]
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3.0
    movsd .LC0(%rip), %xmm1         # Load 3.0
    divsd %xmm1, %xmm0
    
    # Store in B[i]
    movsd %xmm0, (%r13, %rcx, 8)
    
    incq %rcx
    jmp .Lfirst_loop
    
.Lswap:
    # ========== Second loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ==========
    # i = 1
    movq $1, %rcx
    
.Lsecond_loop:
    # Loop while i < n - 1
    movq %rbx, %rax
    decq %rax
    cmpq %rcx, %rax
    jle .Lnext_tstep
    
    # Load B[i-1], B[i], B[i+1]
    movq %rcx, %rax
    decq %rax
    movsd (%r13, %rax, 8), %xmm0    # B[i-1]
    
    movsd (%r13, %rcx, 8), %xmm1    # B[i]
    
    movq %rcx, %rax
    incq %rax
    movsd (%r13, %rax, 8), %xmm2    # B[i+1]
    
    # Sum them: xmm0 = B[i-1] + B[i] + B[i+1]
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3.0
    movsd .LC0(%rip), %xmm1         # Load 3.0
    divsd %xmm1, %xmm0
    
    # Store in A[i]
    movsd %xmm0, (%r12, %rcx, 8)
    
    incq %rcx
    jmp .Lsecond_loop
    
.Lnext_tstep:
    incq %r14
    jmp .Ltstep_loop
    
.Ldone:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
.Lreturn:
    ret

.section .rodata
.align 8
.LC0:
    .double 3.0
