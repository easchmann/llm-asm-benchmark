.globl jacobi2d
.text
jacobi2d:
    # Arguments (System V AMD64 ABI):
    # rdi = tsteps
    # rsi = n
    # rdx = A (pointer to double array)
    # rcx = B (pointer to double array)
    
    # Check if tsteps <= 0
    cmp $0, %rdi
    jle .L_done
    
    # Check if n < 3
    cmp $3, %rsi
    jl .L_done
    
    # Save callee-saved registers we'll use
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbx
    
    # r12 = tsteps
    # r13 = n
    # r14 = A
    # r15 = B
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    
    # Main timestep loop
.L_tstep_loop:
    # For each timestep, first compute B from A, then A from B
    
    # Compute B from A
    mov $1, %r8            # i = 1
.L_b_i_loop:
    lea -1(%r13), %r10     # r10 = n - 1
    cmp %r10, %r8
    jge .L_b_i_done
    
    mov $1, %r9            # j = 1
.L_b_j_loop:
    lea -1(%r13), %r10     # r10 = n - 1
    cmp %r10, %r9
    jge .L_b_j_done
    
    # Calculate current index: i * n + j
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    
    # Load A[i,j], A[i,j-1], A[i,j+1], A[i-1,j], A[i+1,j]
    movsd (%r14,%rax,8), %xmm0    # A[i,j]
    
    # A[i,j-1]
    mov %r8, %r10
    imul %r13, %r10
    add %r9, %r10
    sub $1, %r10
    movsd (%r14,%r10,8), %xmm1
    
    # A[i,j+1]
    mov %r8, %r10
    imul %r13, %r10
    add %r9, %r10
    add $1, %r10
    movsd (%r14,%r10,8), %xmm2
    
    # A[i-1,j]
    mov %r8, %r10
    sub $1, %r10
    imul %r13, %r10
    add %r9, %r10
    movsd (%r14,%r10,8), %xmm3
    
    # A[i+1,j]
    mov %r8, %r10
    add $1, %r10
    imul %r13, %r10
    add %r9, %r10
    movsd (%r14,%r10,8), %xmm4
    
    # B[i,j] = 0.2 * (A[i,j] + A[i,j-1] + A[i,j+1] + A[i-1,j] + A[i+1,j])
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    
    mulsd .L_coeff(%rip), %xmm0   # multiply by 0.2
    
    # Store B[i,j]
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd %xmm0, (%r15,%rax,8)
    
    inc %r9
    jmp .L_b_j_loop
    
.L_b_j_done:
    inc %r8
    jmp .L_b_i_loop
    
.L_b_i_done:
    
    # Compute A from B
    mov $1, %r8            # i = 1
.L_a_i_loop:
    lea -1(%r13), %r10     # r10 = n - 1
    cmp %r10, %r8
    jge .L_a_i_done
    
    mov $1, %r9            # j = 1
.L_a_j_loop:
    lea -1(%r13), %r10     # r10 = n - 1
    cmp %r10, %r9
    jge .L_a_j_done
    
    # Calculate current index: i * n + j
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    
    # Load B[i,j], B[i,j-1], B[i,j+1], B[i-1,j], B[i+1,j]
    movsd (%r15,%rax,8), %xmm0    # B[i,j]
    
    # B[i,j-1]
    mov %r8, %r10
    imul %r13, %r10
    add %r9, %r10
    sub $1, %r10
    movsd (%r15,%r10,8), %xmm1
    
    # B[i,j+1]
    mov %r8, %r10
    imul %r13, %r10
    add %r9, %r10
    add $1, %r10
    movsd (%r15,%r10,8), %xmm2
    
    # B[i-1,j]
    mov %r8, %r10
    sub $1, %r10
    imul %r13, %r10
    add %r9, %r10
    movsd (%r15,%r10,8), %xmm3
    
    # B[i+1,j]
    mov %r8, %r10
    add $1, %r10
    imul %r13, %r10
    add %r9, %r10
    movsd (%r15,%r10,8), %xmm4
    
    # A[i,j] = 0.2 * (B[i,j] + B[i,j-1] + B[i,j+1] + B[i-1,j] + B[i+1,j])
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    
    mulsd .L_coeff(%rip), %xmm0   # multiply by 0.2
    
    # Store A[i,j]
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd %xmm0, (%r14,%rax,8)
    
    inc %r9
    jmp .L_a_j_loop
    
.L_a_j_done:
    inc %r8
    jmp .L_a_i_loop
    
.L_a_i_done:
    
    # Decrement timestep counter
    dec %r12
    jg .L_tstep_loop
    
    # Restore callee-saved registers
    pop %rbx
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    
.L_done:
    ret

.data
.L_coeff:
    .double 0.2
