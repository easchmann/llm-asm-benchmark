.text
.globl jacobi1d

jacobi1d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A (pointer to double array)
    # rcx = B (pointer to double array)
    
    # Check if tsteps <= 0 or n <= 2
    test %rdi, %rdi
    jle .done
    cmp $2, %rsi
    jle .done
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    
    # r12 = n
    mov %rsi, %r12
    
    # r13 = n - 1 (loop bound for interior elements)
    mov %rsi, %r13
    sub $1, %r13
    
    # r8 = step counter
    xor %r8, %r8
    
.step_loop:
    # Check if we've done enough iterations
    cmp %rdi, %r8
    jge .restore_and_done
    
    # First pass: Update B from A for indices 1 to n-2
    mov $1, %r9         # r9 = i (current index)
    
.b_update_loop:
    # Loop condition: i < n-1 (i.e., i <= n-2)
    cmp %r13, %r9
    jge .a_update_start
    
    # Calculate B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    
    # Load A[i-1]
    mov %r9, %rax
    sub $1, %rax
    movsd (%rdx, %rax, 8), %xmm0
    
    # Add A[i]
    movsd (%rdx, %r9, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add A[i+1]
    mov %r9, %rax
    add $1, %rax
    movsd (%rdx, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Divide by 3
    movsd .div3(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    # Store B[i]
    movsd %xmm0, (%rcx, %r9, 8)
    
    inc %r9
    jmp .b_update_loop
    
.a_update_start:
    # Second pass: Update A from B for indices 1 to n-2
    mov $1, %r9         # r9 = i (current index)
    
.a_update_loop:
    # Loop condition: i < n-1 (i.e., i <= n-2)
    cmp %r13, %r9
    jge .step_next
    
    # Calculate A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    
    # Load B[i-1]
    mov %r9, %rax
    sub $1, %rax
    movsd (%rcx, %rax, 8), %xmm0
    
    # Add B[i]
    movsd (%rcx, %r9, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add B[i+1]
    mov %r9, %rax
    add $1, %rax
    movsd (%rcx, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Divide by 3
    movsd .div3(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    # Store A[i]
    movsd %xmm0, (%rdx, %r9, 8)
    
    inc %r9
    jmp .a_update_loop
    
.step_next:
    inc %r8
    jmp .step_loop
    
.restore_and_done:
    pop %r13
    pop %r12
    pop %rbx
    
.done:
    ret

.section .rodata
.div3:
    .double 3.0
