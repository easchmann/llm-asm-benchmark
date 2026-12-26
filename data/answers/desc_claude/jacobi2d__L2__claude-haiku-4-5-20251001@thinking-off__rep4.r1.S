.global jacobi2d
.text

jacobi2d:
    # Arguments:
    # rdi = tsteps (long)
    # rsi = n (long)
    # rdx = A (double*)
    # rcx = B (double*)
    
    push rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Handle edge case: tsteps <= 0
    test %rdi, %rdi
    jle .exit
    
    # Handle edge case: n < 3
    cmp $3, %rsi
    jl .exit
    
    mov %rsi, %r10
    sub $2, %r10          # r10 = n - 2 (loop limit for interior)
    
.tstep_loop:
    # Inner loop: compute B from A
    mov $1, %r8           # i = 1
    
.i_loop_b:
    cmp %r10, %r8
    jge .compute_a
    
    mov $1, %r9           # j = 1
    
.j_loop_b:
    cmp %r10, %r9
    jge .next_i_b
    
    # Compute B[i,j] = 0.2 * (A[i,j] + A[i,j-1] + A[i,j+1] + A[i-1,j] + A[i+1,j])
    
    # Calculate index for A[i,j]
    mov %r8, %r11
    imul %rsi, %r11
    add %r9, %r11         # r11 = i*n + j
    shl $3, %r11          # r11 *= 8
    
    movsd (%rdx, %r11), %xmm0  # A[i,j]
    
    # A[i,j-1]
    mov %r8, %r12
    imul %rsi, %r12
    add %r9, %r12
    sub $1, %r12
    shl $3, %r12
    movsd (%rdx, %r12), %xmm1
    addsd %xmm1, %xmm0
    
    # A[i,j+1]
    mov %r8, %r12
    imul %rsi, %r12
    add %r9, %r12
    add $1, %r12
    shl $3, %r12
    movsd (%rdx, %r12), %xmm1
    addsd %xmm1, %xmm0
    
    # A[i-1,j]
    mov %r8, %r12
    sub $1, %r12
    imul %rsi, %r12
    add %r9, %r12
    shl $3, %r12
    movsd (%rdx, %r12), %xmm1
    addsd %xmm1, %xmm0
    
    # A[i+1,j]
    mov %r8, %r12
    add $1, %r12
    imul %rsi, %r12
    add %r9, %r12
    shl $3, %r12
    movsd (%rdx, %r12), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2
    mulsd .coeff(%rip), %xmm0
    
    # Store in B[i,j]
    mov %r8, %r11
    imul %rsi, %r11
    add %r9, %r11
    shl $3, %r11
    movsd %xmm0, (%rcx, %r11)
    
    inc %r9
    jmp .j_loop_b
    
.next_i_b:
    inc %r8
    jmp .i_loop_b
    
.compute_a:
    # Inner loop: compute A from B
    mov $1, %r8           # i = 1
    
.i_loop_a:
    cmp %r10, %r8
    jge .next_tstep
    
    mov $1, %r9           # j = 1
    
.j_loop_a:
    cmp %r10, %r9
    jge .next_i_a
    
    # Compute A[i,j] = 0.2 * (B[i,j] + B[i,j-1] + B[i,j+1] + B[i-1,j] + B[i+1,j])
    
    mov %r8, %r11
    imul %rsi, %r11
    add %r9, %r11
    shl $3, %r11
    
    movsd (%rcx, %r11), %xmm0  # B[i,j]
    
    # B[i,j-1]
    mov %r8, %r12
    imul %rsi, %r12
    add %r9, %r12
    sub $1, %r12
    shl $3, %r12
    movsd (%rcx, %r12), %xmm1
    addsd %xmm1, %xmm0
    
    # B[i,j+1]
    mov %r8, %r12
    imul %rsi, %r12
    add %r9, %r12
    add $1, %r12
    shl $3, %r12
    movsd (%rcx, %r12), %xmm1
    addsd %xmm1, %xmm0
    
    # B[i-1,j]
    mov %r8, %r12
    sub $1, %r12
    imul %rsi, %r12
    add %r9, %r12
    shl $3, %r12
    movsd (%rcx, %r12), %xmm1
    addsd %xmm1, %xmm0
    
    # B[i+1,j]
    mov %r8, %r12
    add $1, %r12
    imul %rsi, %r12
    add %r9, %r12
    shl $3, %r12
    movsd (%rcx, %r12), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2
    mulsd .coeff(%rip), %xmm0
    
    # Store in A[i,j]
    mov %r8, %r11
    imul %rsi, %r11
    add %r9, %r11
    shl $3, %r11
    movsd %xmm0, (%rdx, %r11)
    
    inc %r9
    jmp .j_loop_a
    
.next_i_a:
    inc %r8
    jmp .i_loop_a
    
.next_tstep:
    dec %rdi
    jnz .tstep_loop
    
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
