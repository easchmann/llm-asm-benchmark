.globl jacobi1d
.align 16
jacobi1d:
    # Arguments (System V x86-64):
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Check if tsteps <= 0 or n < 3
    cmp $0, %rdi
    jle .L_return
    cmp $3, %rsi
    jl .L_return
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # r12 = A
    # r13 = B
    # r14 = n
    # r15 = tsteps
    mov %rdx, %r12
    mov %rcx, %r13
    mov %rsi, %r14
    mov %rdi, %r15
    
    # Main time loop
    xor %rbx, %rbx          # rbx = t (time step counter)
    
.L_time_loop:
    cmp %r15, %rbx
    jge .L_done
    
    # First inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    # r8 will be i counter
    
    mov $1, %r8             # i = 1
    
.L_first_loop:
    mov %r14, %rax
    dec %rax                # rax = n - 1
    cmp %rax, %r8           # i < n-1?
    jge .L_first_loop_done
    
    # Load A[i-1], A[i], A[i+1]
    mov %r8, %r9
    dec %r9
    movsd (%r12, %r9, 8), %xmm0   # A[i-1]
    
    movsd (%r12, %r8, 8), %xmm1    # A[i]
    
    mov %r8, %r9
    inc %r9
    movsd (%r12, %r9, 8), %xmm2   # A[i+1]
    
    # Sum them: xmm0 = A[i-1] + A[i] + A[i+1]
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3.0
    movsd .L_three(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    # Store in B[i]
    movsd %xmm0, (%r13, %r8, 8)
    
    inc %r8
    jmp .L_first_loop
    
.L_first_loop_done:
    
    # Second inner loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    mov $1, %r8             # i = 1
    
.L_second_loop:
    mov %r14, %rax
    dec %rax                # rax = n - 1
    cmp %rax, %r8           # i < n-1?
    jge .L_second_loop_done
    
    # Load B[i-1], B[i], B[i+1]
    mov %r8, %r9
    dec %r9
    movsd (%r13, %r9, 8), %xmm0   # B[i-1]
    
    movsd (%r13, %r8, 8), %xmm1    # B[i]
    
    mov %r8, %r9
    inc %r9
    movsd (%r13, %r9, 8), %xmm2   # B[i+1]
    
    # Sum them: xmm0 = B[i-1] + B[i] + B[i+1]
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3.0
    movsd .L_three(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    # Store in A[i]
    movsd %xmm0, (%r12, %r8, 8)
    
    inc %r8
    jmp .L_second_loop
    
.L_second_loop_done:
    
    inc %rbx
    jmp .L_time_loop
    
.L_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    
.L_return:
    ret

.section .rodata
.align 8
.L_three:
    .double 3.0
