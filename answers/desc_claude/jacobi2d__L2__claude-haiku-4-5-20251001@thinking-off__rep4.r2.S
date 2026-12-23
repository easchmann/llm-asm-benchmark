.global jacobi2d
.text

jacobi2d:
    # Arguments:
    # rdi = tsteps (long)
    # rsi = n (long)
    # rdx = A (double*)
    # rcx = B (double*)
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Handle edge case: tsteps <= 0
    testq %rdi, %rdi
    jle .exit
    
    # Handle edge case: n < 3
    cmpq $3, %rsi
    jl .exit
    
    movq %rsi, %r10
    subq $2, %r10          # r10 = n - 2 (loop limit for interior)
    
.tstep_loop:
    # Inner loop: compute B from A
    movq $1, %r8           # i = 1
    
.i_loop_b:
    cmpq %r10, %r8
    jge .compute_a
    
    movq $1, %r9           # j = 1
    
.j_loop_b:
    cmpq %r10, %r9
    jge .next_i_b
    
    # Compute B[i,j] = 0.2 * (A[i,j] + A[i,j-1] + A[i,j+1] + A[i-1,j] + A[i+1,j])
    
    # Calculate index for A[i,j]
    movq %r8, %r11
    imulq %rsi, %r11
    addq %r9, %r11         # r11 = i*n + j
    shlq $3, %r11          # r11 *= 8
    
    movsd (%rdx, %r11), %xmm0  # A[i,j]
    
    # A[i,j-1]
    movq %r8, %r12
    imulq %rsi, %r12
    addq %r9, %r12
    subq $1, %r12
    shlq $3, %r12
    movsd (%rdx, %r12), %xmm1
    addsd %xmm1, %xmm0
    
    # A[i,j+1]
    movq %r8, %r12
    imulq %rsi, %r12
    addq %r9, %r12
    addq $1, %r12
    shlq $3, %r12
    movsd (%rdx, %r12), %xmm1
    addsd %xmm1, %xmm0
    
    # A[i-1,j]
    movq %r8, %r12
    subq $1, %r12
    imulq %rsi, %r12
    addq %r9, %r12
    shlq $3, %r12
    movsd (%rdx, %r12), %xmm1
    addsd %xmm1, %xmm0
    
    # A[i+1,j]
    movq %r8, %r12
    addq $1, %r12
    imulq %rsi, %r12
    addq %r9, %r12
    shlq $3, %r12
    movsd (%rdx, %r12), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2
    mulsd .coeff(%rip), %xmm0
    
    # Store in B[i,j]
    movq %r8, %r11
    imulq %rsi, %r11
    addq %r9, %r11
    shlq $3, %r11
    movsd %xmm0, (%rcx, %r11)
    
    incq %r9
    jmp .j_loop_b
    
.next_i_b:
    incq %r8
    jmp .i_loop_b
    
.compute_a:
    # Inner loop: compute A from B
    movq $1, %r8           # i = 1
    
.i_loop_a:
    cmpq %r10, %r8
    jge .next_tstep
    
    movq $1, %r9           # j = 1
    
.j_loop_a:
    cmpq %r10, %r9
    jge .next_i_a
    
    # Compute A[i,j] = 0.2 * (B[i,j] + B[i,j-1] + B[i,j+1] + B[i-1,j] + B[i+1,j])
    
    movq %r8, %r11
    imulq %rsi, %r11
    addq %r9, %r11
    shlq $3, %r11
    
    movsd (%rcx, %r11), %xmm0  # B[i,j]
    
    # B[i,j-1]
    movq %r8, %r12
    imulq %rsi, %r12
    addq %r9, %r12
    subq $1, %r12
    shlq $3, %r12
    movsd (%rcx, %r12), %xmm1
    addsd %xmm1, %xmm0
    
    # B[i,j+1]
    movq %r8, %r12
    imulq %rsi, %r12
    addq %r9, %r12
    addq $1, %r12
    shlq $3, %r12
    movsd (%rcx, %r12), %xmm1
    addsd %xmm1, %xmm0
    
    # B[i-1,j]
    movq %r8, %r12
    subq $1, %r12
    imulq %rsi, %r12
    addq %r9, %r12
    shlq $3, %r12
    movsd (%rcx, %r12), %xmm1
    addsd %xmm1, %xmm0
    
    # B[i+1,j]
    movq %r8, %r12
    addq $1, %r12
    imulq %rsi, %r12
    addq %r9, %r12
    shlq $3, %r12
    movsd (%rcx, %r12), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2
    mulsd .coeff(%rip), %xmm0
    
    # Store in A[i,j]
    movq %r8, %r11
    imulq %rsi, %r11
    addq %r9, %r11
    shlq $3, %r11
    movsd %xmm0, (%rdx, %r11)
    
    incq %r9
    jmp .j_loop_a
    
.next_i_a:
    incq %r8
    jmp .i_loop_a
    
.next_tstep:
    decq %rdi
    jnz .tstep_loop
    
.exit:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.coeff:
    .double 0.2
