.globl jacobi2d
.text

jacobi2d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    cmp $0, %rdi
    jle .L_done
    cmp $2, %rsi
    jle .L_done
    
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
    
    movsd .L_coeff(%rip), %xmm15  # xmm15 = 0.2 (keep for all iterations)
    
.L_timestep_loop:
    # Update B from A
    mov $1, %rbx            # rbx = i
    
.L_outer_b:
    cmp %r13, %rbx
    jge .L_update_a
    
    mov $1, %r8             # r8 = j
    
.L_inner_b:
    cmp %r13, %r8
    jge .L_next_row_b
    
    # Calculate index: i*n + j
    mov %rbx, %rax
    imul %r13, %rax
    add %r8, %rax
    
    # Load A[i,j]
    movsd (%r14,%rax,8), %xmm0
    
    # Add A[i-1,j]
    mov %rbx, %r9
    dec %r9
    imul %r13, %r9
    add %r8, %r9
    movsd (%r14,%r9,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add A[i+1,j]
    mov %rbx, %r9
    inc %r9
    imul %r13, %r9
    add %r8, %r9
    movsd (%r14,%r9,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add A[i,j-1]
    mov %r8, %r9
    dec %r9
    mov %rbx, %r10
    imul %r13, %r10
    add %r9, %r10
    movsd (%r14,%r10,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add A[i,j+1]
    mov %r8, %r9
    inc %r9
    mov %rbx, %r10
    imul %r13, %r10
    add %r9, %r10
    movsd (%r14,%r10,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2
    mulsd %xmm15, %xmm0
    
    # Store in B[i,j]
    mov %rbx, %rax
    imul %r13, %rax
    add %r8, %rax
    movsd %xmm0, (%r15,%rax,8)
    
    inc %r8
    jmp .L_inner_b
    
.L_next_row_b:
    inc %rbx
    jmp .L_outer_b
    
.L_update_a:
    # Update A from B
    mov $1, %rbx            # rbx = i
    
.L_outer_a:
    cmp %r13, %rbx
    jge .L_end_iteration
    
    mov $1, %r8             # r8 = j
    
.L_inner_a:
    cmp %r13, %r8
    jge .L_next_row_a
    
    # Calculate index: i*n + j
    mov %rbx, %rax
    imul %r13, %rax
    add %r8, %rax
    
    # Load B[i,j]
    movsd (%r15,%rax,8), %xmm0
    
    # Add B[i-1,j]
    mov %rbx, %r9
    dec %r9
    imul %r13, %r9
    add %r8, %r9
    movsd (%r15,%r9,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add B[i+1,j]
    mov %rbx, %r9
    inc %r9
    imul %r13, %r9
    add %r8, %r9
    movsd (%r15,%r9,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add B[i,j-1]
    mov %r8, %r9
    dec %r9
    mov %rbx, %r10
    imul %r13, %r10
    add %r9, %r10
    movsd (%r15,%r10,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add B[i,j+1]
    mov %r8, %r9
    inc %r9
    mov %rbx, %r10
    imul %r13, %r10
    add %r9, %r10
    movsd (%r15,%r10,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2
    mulsd %xmm15, %xmm0
    
    # Store in A[i,j]
    mov %rbx, %rax
    imul %r13, %rax
    add %r8, %rax
    movsd %xmm0, (%r14,%rax,8)
    
    inc %r8
    jmp .L_inner_a
    
.L_next_row_a:
    inc %rbx
    jmp .L_outer_a
    
.L_end_iteration:
    dec %r12
    jnz .L_timestep_loop
    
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
