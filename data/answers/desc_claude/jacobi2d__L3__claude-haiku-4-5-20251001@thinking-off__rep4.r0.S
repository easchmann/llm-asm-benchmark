.globl jacobi2d
.text

jacobi2d:
    # Arguments:
    # rdi = tsteps (number of iterations)
    # rsi = n (matrix size)
    # rdx = A (pointer to A matrix)
    # rcx = B (pointer to B matrix)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, %r12       # r12 = tsteps
    mov %rsi, %r13      # r13 = n
    mov %rdx, %r14      # r14 = A
    mov %rcx, %r15      # r15 = B
    
    # If tsteps <= 0, return
    test %r12, %r12
    jle .exit
    
    # If n < 3, return (nothing to do)
    cmp $3, %r13
    jl .exit
    
    # Precompute coefficient 0.2 in xmm0
    movsd .coeff(%rip), %xmm0
    
    # Outer loop: for each timestep
    xor %r8, %r8        # r8 = step counter
    
.step_loop:
    cmp %r12, %r8
    jge .exit
    
    # A -> B pass
    # For each interior point (i, j) where 1 <= i,j < n-1
    # B[i,j] = 0.2 * (A[i,j] + A[i-1,j] + A[i+1,j] + A[i,j-1] + A[i,j+1])
    
    mov $1, %r9         # r9 = i
    
.row_loop_ab:
    cmp %r13, %r9
    jge .b_to_a_pass
    
    # Check if i < n-1
    mov %r13, %rax
    dec %rax
    cmp %rax, %r9
    jge .next_row_ab
    
    mov $1, %r10        # r10 = j
    
.col_loop_ab:
    cmp %r13, %r10
    jge .next_row_ab
    
    # Check if j < n-1
    mov %r13, %rax
    dec %rax
    cmp %rax, %r10
    jge .next_col_ab
    
    # Calculate index: i*n + j
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    
    # Load A[i,j]
    movsd (%r14,%rax,8), %xmm1
    
    # Load A[i-1,j]
    mov %r9, %rbx
    dec %rbx
    imul %r13, %rbx
    add %r10, %rbx
    movsd (%r14,%rbx,8), %xmm2
    
    # Load A[i+1,j]
    mov %r9, %rbx
    inc %rbx
    imul %r13, %rbx
    add %r10, %rbx
    movsd (%r14,%rbx,8), %xmm3
    
    # Load A[i,j-1]
    mov %r10, %rbx
    dec %rbx
    mov %r9, %rax
    imul %r13, %rax
    add %rbx, %rax
    movsd (%r14,%rax,8), %xmm4
    
    # Load A[i,j+1]
    mov %r10, %rbx
    inc %rbx
    mov %r9, %rax
    imul %r13, %rax
    add %rbx, %rax
    movsd (%r14,%rax,8), %xmm5
    
    # Sum = A[i,j] + A[i-1,j] + A[i+1,j] + A[i,j-1] + A[i,j+1]
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    
    # Multiply by 0.2
    mulsd %xmm0, %xmm1
    
    # Store in B[i,j]
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd %xmm1, (%r15,%rax,8)
    
.next_col_ab:
    inc %r10
    jmp .col_loop_ab
    
.next_row_ab:
    inc %r9
    jmp .row_loop_ab
    
.b_to_a_pass:
    # B -> A pass
    # For each interior point (i, j) where 1 <= i,j < n-1
    # A[i,j] = 0.2 * (B[i,j] + B[i-1,j] + B[i+1,j] + B[i,j-1] + B[i,j+1])
    
    mov $1, %r9         # r9 = i
    
.row_loop_ba:
    cmp %r13, %r9
    jge .next_step
    
    # Check if i < n-1
    mov %r13, %rax
    dec %rax
    cmp %rax, %r9
    jge .next_row_ba
    
    mov $1, %r10        # r10 = j
    
.col_loop_ba:
    cmp %r13, %r10
    jge .next_row_ba
    
    # Check if j < n-1
    mov %r13, %rax
    dec %rax
    cmp %rax, %r10
    jge .next_col_ba
    
    # Calculate index: i*n + j
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    
    # Load B[i,j]
    movsd (%r15,%rax,8), %xmm1
    
    # Load B[i-1,j]
    mov %r9, %rbx
    dec %rbx
    imul %r13, %rbx
    add %r10, %rbx
    movsd (%r15,%rbx,8), %xmm2
    
    # Load B[i+1,j]
    mov %r9, %rbx
    inc %rbx
    imul %r13, %rbx
    add %r10, %rbx
    movsd (%r15,%rbx,8), %xmm3
    
    # Load B[i,j-1]
    mov %r10, %rbx
    dec %rbx
    mov %r9, %rax
    imul %r13, %rax
    add %rbx, %rax
    movsd (%r15,%rax,8), %xmm4
    
    # Load B[i,j+1]
    mov %r10, %rbx
    inc %rbx
    mov %r9, %rax
    imul %r13, %rax
    add %rbx, %rax
    movsd (%r15,%rax,8), %xmm5
    
    # Sum = B[i,j] + B[i-1,j] + B[i+1,j] + B[i,j-1] + B[i,j+1]
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    
    # Multiply by 0.2
    mulsd %xmm0, %xmm1
    
    # Store in A[i,j]
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd %xmm1, (%r14,%rax,8)
    
.next_col_ba:
    inc %r10
    jmp .col_loop_ba
    
.next_row_ba:
    inc %r9
    jmp .row_loop_ba
    
.next_step:
    inc %r8
    jmp .step_loop
    
.exit:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.coeff:
    .double 0.2
