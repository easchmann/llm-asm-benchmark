.globl jacobi1d

jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = A (pointer)
    # rcx = B (pointer)
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Store parameters in callee-saved registers
    mov %rdi, %r12  # r12 = tsteps
    mov %rsi, %r13  # r13 = n
    mov %rdx, %r14  # r14 = A
    mov %rcx, %r15  # r15 = B
    
    # Check if tsteps <= 0 or n < 3
    test %r12, %r12
    jle .done
    
    cmp $3, %r13
    jl .done
    
    # Compute n - 1
    lea -1(%r13), %r10  # r10 = n - 1
    
    # r8 = time step counter
    xor %r8, %r8
    
.time_loop:
    cmp %r12, %r8
    jge .done
    
    # Phase 1: Compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    
    mov $1, %rbx
    
.b_compute_loop:
    cmp %r10, %rbx
    jge .a_compute_phase
    
    movsd -8(%r14, %rbx, 8), %xmm0
    movsd (%r14, %rbx, 8), %xmm1
    addsd %xmm1, %xmm0
    movsd 8(%r14, %rbx, 8), %xmm1
    addsd %xmm1, %xmm0
    
    movsd .one_third(%rip), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd %xmm0, (%r15, %rbx, 8)
    
    inc %rbx
    jmp .b_compute_loop
    
.a_compute_phase:
    # Phase 2: Compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    
    mov $1, %rbx
    
.a_compute_loop:
    cmp %r10, %rbx
    jge .time_loop_next
    
    movsd -8(%r15, %rbx, 8), %xmm0
    movsd (%r15, %rbx, 8), %xmm1
    addsd %xmm1, %xmm0
    movsd 8(%r15, %rbx, 8), %xmm1
    addsd %xmm1, %xmm0
    
    movsd .one_third(%rip), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd %xmm0, (%r14, %rbx, 8)
    
    inc %rbx
    jmp .a_compute_loop
    
.time_loop_next:
    inc %r8
    jmp .time_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.one_third: .double 0.3333333333333333
