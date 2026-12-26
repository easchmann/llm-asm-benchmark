.globl jacobi1d
.type jacobi1d, @function

jacobi1d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Handle edge case where tsteps <= 0
    cmp $0, %rdi
    jle .done
    
    # Handle edge case where n <= 2
    cmp $2, %rsi
    jle .done
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # r12 = tsteps
    # r13 = n
    # r14 = A
    # r15 = B
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    
    # Main time loop
    xor %rbx, %rbx           # t = 0
    
.time_loop:
    cmp %r12, %rbx
    jge .time_loop_end
    
    # First inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    mov $1, %r8              # i = 1
    
.first_loop:
    cmp %r13, %r8
    jge .first_loop_end
    sub $1, %r8              # i < n - 1, so i <= n - 2
    cmp %r8, %r13
    jle .first_loop_end
    mov $1, %r8
    
.first_loop_inner:
    cmp %r13, %r8
    jge .first_loop_end
    
    # Load A[i-1], A[i], A[i+1]
    mov %r8, %r9
    sub $1, %r9
    movsd (%r14,%r9,8), %xmm0   # A[i-1]
    movsd (%r14,%r8,8), %xmm1   # A[i]
    mov %r8, %r9
    add $1, %r9
    movsd (%r14,%r9,8), %xmm2   # A[i+1]
    
    # Sum them
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3.0
    movsd .LC0(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    # Store in B[i]
    movsd %xmm0, (%r15,%r8,8)
    
    add $1, %r8
    cmp %r13, %r8
    jl .first_loop_inner
    
.first_loop_end:
    
    # Second inner loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    mov $1, %r8              # i = 1
    
.second_loop:
    cmp %r13, %r8
    jge .second_loop_end
    
    # Load B[i-1], B[i], B[i+1]
    mov %r8, %r9
    sub $1, %r9
    movsd (%r15,%r9,8), %xmm0   # B[i-1]
    movsd (%r15,%r8,8), %xmm1   # B[i]
    mov %r8, %r9
    add $1, %r9
    movsd (%r15,%r9,8), %xmm2   # B[i+1]
    
    # Sum them
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3.0
    movsd .LC0(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    # Store in A[i]
    movsd %xmm0, (%r14,%r8,8)
    
    add $1, %r8
    cmp %r13, %r8
    jl .second_loop
    
.second_loop_end:
    
    add $1, %rbx
    jmp .time_loop
    
.time_loop_end:
    
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
.done:
    ret

.section .rodata
.LC0:
    .double 3.0
