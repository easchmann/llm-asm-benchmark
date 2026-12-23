.globl jacobi1d
jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Check if tsteps is 0
    cmp $0, %rdi
    jle exit_early
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # r12 = tsteps
    # r13 = n
    # rbx = A
    # r14 = B
    # r15 = n-1
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %rbx
    mov %rcx, %r14
    lea -1(%r13), %r15
    
    # Load 3.0 into xmm15 for division
    movsd div_const(%rip), %xmm15
    
time_loop:
    # Update B based on A
    mov $1, %r9
    
b_loop:
    cmp %r15, %r9
    jge b_loop_end
    
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    movsd -8(%rbx, %r9, 8), %xmm0
    addsd 0(%rbx, %r9, 8), %xmm0
    addsd 8(%rbx, %r9, 8), %xmm0
    divsd %xmm15, %xmm0
    movsd %xmm0, 0(%r14, %r9, 8)
    
    inc %r9
    jmp b_loop
    
b_loop_end:
    # Update A based on B
    mov $1, %r9
    
a_loop:
    cmp %r15, %r9
    jge a_loop_end
    
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    movsd -8(%r14, %r9, 8), %xmm0
    addsd 0(%r14, %r9, 8), %xmm0
    addsd 8(%r14, %r9, 8), %xmm0
    divsd %xmm15, %xmm0
    movsd %xmm0, 0(%rbx, %r9, 8)
    
    inc %r9
    jmp a_loop
    
a_loop_end:
    dec %r12
    cmp $0, %r12
    jg time_loop
    
exit:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

exit_early:
    ret

.section .data
div_const:
    .double 3.0
