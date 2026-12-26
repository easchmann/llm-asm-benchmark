.globl jacobi2d
jacobi2d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Precompute constants
    movq %rsi, %r13
    shlq $3, %r13          # r13 = n*8 (row stride in bytes)
    
    leaq -2(%rsi), %rbx    # rbx = n-2 (upper bound for interior indices)
    
    xorq %r14, %r14        # r14 = timestep counter
    
.time_loop:
    cmpq %rdi, %r14
    jge .done
    
    # ===== Update B from A =====
    movq $1, %r9           # i = 1
    
.b_i_loop:
    cmpq %rbx, %r9
    jg .a_update
    
    movq $1, %r11          # j = 1
    
.b_j_loop:
    cmpq %rbx, %r11
    jg .b_i_next
    
    # Calculate index: i*n + j
    movq %r9, %r12
    imulq %rsi, %r12
    addq %r11, %r12        # r12 = i*n + j
    
    # Calculate byte offset
    movq %r12, %r15
    shlq $3, %r15          # r15 = (i*n + j)*8
    
    # Load and sum values from A
    movsd (%rdx,%r15), %xmm0    # A[i,j]
    
    # A[i,j-1]
    movsd -8(%rdx,%r15), %xmm1
    addsd %xmm1, %xmm0
    
    # A[i,j+1]
    movsd 8(%rdx,%r15), %xmm1
    addsd %xmm1, %xmm0
    
    # A[i-1,j]: offset is r15 - r13
    movq %r15, %rax
    subq %r13, %rax
    movsd (%rdx,%rax), %xmm1
    addsd %xmm1, %xmm0
    
    # A[i+1,j]: offset is r15 + r13
    movq %r15, %rax
    addq %r13, %rax
    movsd (%rdx,%rax), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2
    movsd .const_0_2(%rip), %xmm1
    mulsd %xmm1, %xmm0
    
    # Store in B[i,j]
    movsd %xmm0, (%rcx,%r15)
    
    addq $1, %r11
    jmp .b_j_loop
    
.b_i_next:
    addq $1, %r9
    jmp .b_i_loop
    
.a_update:
    # ===== Update A from B =====
    movq $1, %r9           # i = 1
    
.a_i_loop:
    cmpq %rbx, %r9
    jg .time_step_done
    
    movq $1, %r11          # j = 1
    
.a_j_loop:
    cmpq %rbx, %r11
    jg .a_i_next
    
    # Calculate index: i*n + j
    movq %r9, %r12
    imulq %rsi, %r12
    addq %r11, %r12        # r12 = i*n + j
    
    # Calculate byte offset
    movq %r12, %r15
    shlq $3, %r15          # r15 = (i*n + j)*8
    
    # Load and sum values from B
    movsd (%rcx,%r15), %xmm0    # B[i,j]
    
    # B[i,j-1]
    movsd -8(%rcx,%r15), %xmm1
    addsd %xmm1, %xmm0
    
    # B[i,j+1]
    movsd 8(%rcx,%r15), %xmm1
    addsd %xmm1, %xmm0
    
    # B[i-1,j]: offset is r15 - r13
    movq %r15, %rax
    subq %r13, %rax
    movsd (%rcx,%rax), %xmm1
    addsd %xmm1, %xmm0
    
    # B[i+1,j]: offset is r15 + r13
    movq %r15, %rax
    addq %r13, %rax
    movsd (%rcx,%rax), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2
    movsd .const_0_2(%rip), %xmm1
    mulsd %xmm1, %xmm0
    
    # Store in A[i,j]
    movsd %xmm0, (%rdx,%r15)
    
    addq $1, %r11
    jmp .a_j_loop
    
.a_i_next:
    addq $1, %r9
    jmp .a_i_loop
    
.time_step_done:
    addq $1, %r14
    jmp .time_loop
    
.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.data
.const_0_2:
    .double 0.2
