.globl jacobi2d
.text

jacobi2d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Check if tsteps <= 0 or n <= 2
    cmp $0, %rdi
    jle .L_done
    cmp $2, %rsi
    jle .L_done
    
    # Save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12          # r12 = tsteps
    mov %rsi, %r13          # r13 = n
    mov %rdx, %r14          # r14 = A
    mov %rcx, %r15          # r15 = B
    
.L_timestep_loop:
    # Do B = 0.2 * (A + neighbors)
    mov $1, %rbx            # rbx = i (row counter)
    
.L_outer_loop_b:
    cmp %r13, %rbx
    jge .L_swap_arrays
    
    mov $1, %r8             # r8 = j (column counter)
    
.L_inner_loop_b:
    cmp %r13, %r8
    jge .L_next_row_b
    
    # Calculate index for element (i, j): i*n + j
    mov %rbx, %rax
    imul %r13, %rax
    add %r8, %rax
    
    # Load A[i,j]
    movsd (%r14,%rax,8), %xmm0
    
    # Load A[i-1,j] and add
    mov %rbx, %r9
    dec %r9
    imul %r13, %r9
    add %r8, %r9
    movsd (%r14,%r9,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Load A[i+1,j] and add
    mov %rbx, %r9
    inc %r9
    imul %r13, %r9
    add %r8, %r9
    movsd (%r14,%r9,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Load A[i,j-1] and add
    mov %rbx, %r9
    imul %r13, %r9
    add %r8, %r9
    dec %r9
    movsd (%r14,%r9,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Load A[i,j+1] and add
    mov %rbx, %r9
    imul %r13, %r9
    add %r8, %r9
    inc %r9
    movsd (%r14,%r9,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2
    movsd .L_coeff(%rip), %xmm1
    mulsd %xmm1, %xmm0
    
    # Store in B[i,j]
    mov %rbx, %rax
    imul %r13, %rax
    add %r8, %rax
    movsd %xmm0, (%r15,%rax,8)
    
    inc %r8
    jmp .L_inner_loop_b
    
.L_next_row_b:
    inc %rbx
    jmp .L_outer_loop_b
    
.L_swap_arrays:
    # Swap A and B pointers
    mov %r14, %rax
    mov %r15, %r14
    mov %rax, %r15
    
    dec %r12
    jnz .L_timestep_loop
    
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    
.L_done:
    ret

.section .rodata
.align 8
.L_coeff:
    .double 0.2
