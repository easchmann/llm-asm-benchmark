.section .data
.align 8
three: .double 3.0

.section .text
.globl jacobi1d

jacobi1d:
    # %rdi = tsteps (long)
    # %rsi = n (long)
    # %rdx = *A (double*)
    # %rcx = *B (double*)
    
    # Basic check
    test %rdi, %rdi
    jle .return        # No time steps, return
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Set up registers
    mov %rdx, %r12     # r12 = A
    mov %rcx, %r13     # r13 = B
    mov %rsi, %r14     # r14 = n
    lea -1(%rsi), %r15 # r15 = n - 1 (loop limit)
    
    # Main time step loop
.time_loop:
    # Update B[1..n-2] = average of A[i-1], A[i], A[i+1]
    mov $1, %rax       # i = 1
    
.b_update:
    cmp %r15, %rax     # i < n-1 ?
    jge .a_update_start
    
    # Load and sum A[i-1] + A[i] + A[i+1]
    movsd -8(%r12, %rax, 8), %xmm0  # A[i-1]
    movsd (%r12, %rax, 8), %xmm1    # A[i]
    addsd %xmm1, %xmm0
    
    movsd 8(%r12, %rax, 8), %xmm1   # A[i+1]
    addsd %xmm1, %xmm0
    
    # Divide by 3.0
    movsd three(%rip), %xmm2
    divsd %xmm2, %xmm0
    
    # Store to B[i]
    movsd %xmm0, (%r13, %rax, 8)
    
    inc %rax
    jmp .b_update
    
.a_update_start:
    # Update A[1..n-2] = average of B[i-1], B[i], B[i+1]
    mov $1, %rax       # i = 1
    
.a_update:
    cmp %r15, %rax     # i < n-1 ?
    jge .time_step_done
    
    # Load and sum B[i-1] + B[i] + B[i+1]
    movsd -8(%r13, %rax, 8), %xmm0  # B[i-1]
    movsd (%r13, %rax, 8), %xmm1    # B[i]
    addsd %xmm1, %xmm0
    
    movsd 8(%r13, %rax, 8), %xmm1   # B[i+1]
    addsd %xmm1, %xmm0
    
    # Divide by 3.0
    movsd three(%rip), %xmm2
    divsd %xmm2, %xmm0
    
    # Store to A[i]
    movsd %xmm0, (%r12, %rax, 8)
    
    inc %rax
    jmp .a_update
    
.time_step_done:
    dec %rdi
    jnz .time_loop
    
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
.return:
    ret
