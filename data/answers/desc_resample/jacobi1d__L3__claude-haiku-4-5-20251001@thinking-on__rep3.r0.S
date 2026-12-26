.globl jacobi1d
jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Check if n < 3
    cmp $3, %rsi
    jl .done
    
    # Save callee-saved registers
    pushq %r12
    pushq %r13
    
    mov %rdi, %r8   # r8 = tsteps
    mov %rsi, %r9   # r9 = n
    mov %rdx, %r10  # r10 = A
    mov %rcx, %r11  # r11 = B
    lea -1(%r9), %r12  # r12 = n - 1 (loop limit)
    
.tstep_loop:
    # Update B from A for indices 1 to n-2
    mov $1, %r13    # i = 1
    
.b_loop:
    cmp %r13, %r12
    jle .a_start    # if i >= n-1, go to A update
    
    # Get the three elements: A[i-1], A[i], A[i+1]
    mov %r13, %rax
    sub $1, %rax
    movsd (%r10, %rax, 8), %xmm0  # A[i-1]
    
    movsd (%r10, %r13, 8), %xmm1  # A[i]
    addsd %xmm1, %xmm0
    
    mov %r13, %rax
    add $1, %rax
    movsd (%r10, %rax, 8), %xmm2  # A[i+1]
    addsd %xmm2, %xmm0
    
    # Divide by 3
    movsd .div3(%rip), %xmm3
    divsd %xmm3, %xmm0
    
    # B[i] = result
    movsd %xmm0, (%r11, %r13, 8)
    
    inc %r13
    jmp .b_loop
    
.a_start:
    # Update A from B for indices 1 to n-2
    mov $1, %r13    # i = 1
    
.a_loop:
    cmp %r13, %r12
    jle .tstep_next    # if i >= n-1, go to next timestep
    
    # Get the three elements: B[i-1], B[i], B[i+1]
    mov %r13, %rax
    sub $1, %rax
    movsd (%r11, %rax, 8), %xmm0  # B[i-1]
    
    movsd (%r11, %r13, 8), %xmm1  # B[i]
    addsd %xmm1, %xmm0
    
    mov %r13, %rax
    add $1, %rax
    movsd (%r11, %rax, 8), %xmm2  # B[i+1]
    addsd %xmm2, %xmm0
    
    # Divide by 3
    movsd .div3(%rip), %xmm3
    divsd %xmm3, %xmm0
    
    # A[i] = result
    movsd %xmm0, (%r10, %r13, 8)
    
    inc %r13
    jmp .a_loop
    
.tstep_next:
    dec %r8
    jnz .tstep_loop
    
    popq %r13
    popq %r12
    
.done:
    ret

.section .data
.align 8
.div3: .double 3.0
