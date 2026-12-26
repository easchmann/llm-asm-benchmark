.globl jacobi1d
.text

jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = A (pointer)
    # rcx = B (pointer)
    
    # Check if tsteps <= 0 or n < 3
    cmp $0, %rdi
    jle .return
    cmp $3, %rsi
    jl .return
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    
    # r12 = tsteps
    # r13 = n
    # rbx = A
    # r8 = B
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %rbx
    mov %rcx, %r8
    
.tstep_loop:
    # First inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # for i from 1 to n-2 (inclusive)
    
    mov $1, %r9  # i = 1
    
.first_loop:
    # Continue while i < n-1 (i.e., i <= n-2)
    lea -1(%r13), %r10  # r10 = n-1
    cmp %r10, %r9
    jge .first_loop_done
    
    # Load A[i-1], A[i], A[i+1]
    mov %r9, %r10
    sub $1, %r10
    movsd (%rbx,%r10,8), %xmm0  # A[i-1]
    
    movsd (%rbx,%r9,8), %xmm1   # A[i]
    addsd %xmm1, %xmm0
    
    mov %r9, %r10
    add $1, %r10
    movsd (%rbx,%r10,8), %xmm1  # A[i+1]
    addsd %xmm1, %xmm0
    
    # Divide by 3
    movsd .const_three(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    # Store in B[i]
    movsd %xmm0, (%r8,%r9,8)
    
    add $1, %r9
    jmp .first_loop
    
.first_loop_done:
    # Second inner loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    # for i from 1 to n-2 (inclusive)
    
    mov $1, %r9  # i = 1
    
.second_loop:
    # Continue while i < n-1 (i.e., i <= n-2)
    lea -1(%r13), %r10  # r10 = n-1
    cmp %r10, %r9
    jge .second_loop_done
    
    # Load B[i-1], B[i], B[i+1]
    mov %r9, %r10
    sub $1, %r10
    movsd (%r8,%r10,8), %xmm0   # B[i-1]
    
    movsd (%r8,%r9,8), %xmm1    # B[i]
    addsd %xmm1, %xmm0
    
    mov %r9, %r10
    add $1, %r10
    movsd (%r8,%r10,8), %xmm1   # B[i+1]
    addsd %xmm1, %xmm0
    
    # Divide by 3
    movsd .const_three(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    # Store in A[i]
    movsd %xmm0, (%rbx,%r9,8)
    
    add $1, %r9
    jmp .second_loop
    
.second_loop_done:
    # Decrement tsteps
    sub $1, %r12
    cmp $0, %r12
    jg .tstep_loop
    
    # Restore callee-saved registers
    pop %r13
    pop %r12
    pop %rbx
    
.return:
    ret

.section .rodata
.const_three:
    .double 3.0
