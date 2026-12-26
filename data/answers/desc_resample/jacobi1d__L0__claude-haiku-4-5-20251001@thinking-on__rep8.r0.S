.globl jacobi1d
jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Check if tsteps <= 0 or n <= 2
    cmp $0, %rdi
    jle .done
    
    cmp $3, %rsi
    jl .done
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    
    # Save arguments to callee-saved registers
    mov %rdi, %rbx  # tsteps
    mov %rsi, %r12  # n
    mov %rdx, %r13  # A
    mov %rcx, %r14  # B
    
    # Compute n - 1 for loop bounds
    mov %r12, %r9
    dec %r9  # r9 = n - 1
    
.time_loop:
    test %rbx, %rbx
    jz .restore_and_done
    
    # First inner loop: Update B from A
    mov $1, %r8  # i = 1
    
.loop_b:
    cmp %r9, %r8
    jge .loop_b_done
    
    # Load A[i-1], A[i], A[i+1]
    mov %r8, %r10
    dec %r10
    movsd (%r13, %r10, 8), %xmm0  # A[i-1]
    
    movsd (%r13, %r8, 8), %xmm1  # A[i]
    
    mov %r8, %r10
    inc %r10
    movsd (%r13, %r10, 8), %xmm2  # A[i+1]
    
    # Sum and divide by 3.0
    addsd %xmm1, %xmm0  # xmm0 = A[i-1] + A[i]
    addsd %xmm2, %xmm0  # xmm0 = A[i-1] + A[i] + A[i+1]
    divsd .LC0(%rip), %xmm0  # xmm0 = sum / 3.0
    
    # Store to B[i]
    movsd %xmm0, (%r14, %r8, 8)
    
    inc %r8
    jmp .loop_b
    
.loop_b_done:
    # Second inner loop: Update A from B
    mov $1, %r8  # i = 1
    
.loop_a:
    cmp %r9, %r8
    jge .loop_a_done
    
    # Load B[i-1], B[i], B[i+1]
    mov %r8, %r10
    dec %r10
    movsd (%r14, %r10, 8), %xmm0  # B[i-1]
    
    movsd (%r14, %r8, 8), %xmm1  # B[i]
    
    mov %r8, %r10
    inc %r10
    movsd (%r14, %r10, 8), %xmm2  # B[i+1]
    
    # Sum and divide by 3.0
    addsd %xmm1, %xmm0  # xmm0 = B[i-1] + B[i]
    addsd %xmm2, %xmm0  # xmm0 = B[i-1] + B[i] + B[i+1]
    divsd .LC0(%rip), %xmm0  # xmm0 = sum / 3.0
    
    # Store to A[i]
    movsd %xmm0, (%r13, %r8, 8)
    
    inc %r8
    jmp .loop_a
    
.loop_a_done:
    dec %rbx
    jmp .time_loop
    
.restore_and_done:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
.done:
    ret

.section .rodata
.LC0:
    .double 3.0
