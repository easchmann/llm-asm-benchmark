.text
.globl jacobi2d

jacobi2d:
    push %rbx
    push %r12
    push %r13
    push %r14
    
    mov %rdi, %r12      # r12 = tsteps
    mov %rsi, %r13      # r13 = n
    lea -2(%r13), %r14  # r14 = n - 2 (loop bound)
    
    movsd .LC0(%rip), %xmm2  # xmm2 = 0.2 constant
    
    test %r12, %r12
    jle .L_done
    
.L_timestep_loop:
    # First pass: Update B from A
    mov $1, %r8         # i = 1
    
.L_i_loop_b:
    cmp %r14, %r8
    jg .L_i_loop_b_end
    
    mov $1, %r10        # j = 1
.L_j_loop_b:
    cmp %r14, %r10
    jg .L_j_loop_b_end
    
    # Compute offset: i*n + j
    mov %r8, %rax
    imul %r13, %rax
    add %r10, %rax
    
    # Load and sum 5 neighbors
    movsd (%rdx, %rax, 8), %xmm0        # A[i][j]
    movsd -8(%rdx, %rax, 8), %xmm1      # A[i][j-1]
    addsd %xmm1, %xmm0
    movsd 8(%rdx, %rax, 8), %xmm1       # A[i][j+1]
    addsd %xmm1, %xmm0
    
    mov %rax, %r11
    add %r13, %r11
    movsd (%rdx, %r11, 8), %xmm1        # A[i+1][j]
    addsd %xmm1, %xmm0
    
    mov %rax, %r11
    sub %r13, %r11
    movsd (%rdx, %r11, 8), %xmm1        # A[i-1][j]
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2 and store in B[i][j]
    mulsd %xmm2, %xmm0
    movsd %xmm0, (%rcx, %rax, 8)
    
    inc %r10
    jmp .L_j_loop_b
.L_j_loop_b_end:
    inc %r8
    jmp .L_i_loop_b
.L_i_loop_b_end:
    
    # Second pass: Update A from B
    mov $1, %r8
    
.L_i_loop_a:
    cmp %r14, %r8
    jg .L_i_loop_a_end
    
    mov $1, %r10
.L_j_loop_a:
    cmp %r14, %r10
    jg .L_j_loop_a_end
    
    mov %r8, %rax
    imul %r13, %rax
    add %r10, %rax
    
    movsd (%rcx, %rax, 8), %xmm0        # B[i][j]
    movsd -8(%rcx, %rax, 8), %xmm1      # B[i][j-1]
    addsd %xmm1, %xmm0
    movsd 8(%rcx, %rax, 8), %xmm1       # B[i][j+1]
    addsd %xmm1, %xmm0
    
    mov %rax, %r11
    add %r13, %r11
    movsd (%rcx, %r11, 8), %xmm1        # B[i+1][j]
    addsd %xmm1, %xmm0
    
    mov %rax, %r11
    sub %r13, %r11
    movsd (%rcx, %r11, 8), %xmm1        # B[i-1][j]
    addsd %xmm1, %xmm0
    
    mulsd %xmm2, %xmm0
    movsd %xmm0, (%rdx, %rax, 8)
    
    inc %r10
    jmp .L_j_loop_a
.L_j_loop_a_end:
    inc %r8
    jmp .L_i_loop_a
.L_i_loop_a_end:
    
    dec %r12
    jnz .L_timestep_loop
    
.L_done:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.data
.LC0:
    .double 0.2
