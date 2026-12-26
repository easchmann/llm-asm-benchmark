.globl jacobi2d

jacobi2d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A (pointer)
    # rcx = B (pointer)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, %r12        # r12 = tsteps
    mov %rsi, %r13        # r13 = n
    mov %rdx, %r14        # r14 = A
    mov %rcx, %r15        # r15 = B
    
    # Check if n < 3 or tsteps < 1
    cmp $3, %r13
    jl .done
    cmp $1, %r12
    jl .done
    
    movsd .const_0_2(%rip), %xmm0  # Load 0.2 into xmm0
    
.tstep_loop:
    # Loop over timesteps
    
    # First phase: update B from A
    mov $1, %r8            # i = 1
.loop_i_b:
    cmp %r13, %r8
    jge .phase2
    sub $2, %r8            # Check if i < n-1
    cmp %r8, %r13
    add $2, %r8
    jle .phase2
    
    mov $1, %r9            # j = 1
.loop_j_b:
    cmp %r13, %r9
    jge .next_i_b
    sub $2, %r9            # Check if j < n-1
    cmp %r9, %r13
    add $2, %r9
    jle .next_i_b
    
    # Calculate B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
    
    # Compute indices
    mov %r8, %rax
    imul %r13, %rax        # i * n
    add %r9, %rax          # i*n + j -> index for (i,j)
    
    # Load A[i][j]
    movsd (%r14, %rax, 8), %xmm1
    
    # Load A[i][j-1]
    mov %r9, %rbx
    sub $1, %rbx
    mov %r8, %rax
    imul %r13, %rax
    add %rbx, %rax
    movsd (%r14, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Load A[i][j+1]
    mov %r9, %rbx
    add $1, %rbx
    mov %r8, %rax
    imul %r13, %rax
    add %rbx, %rax
    movsd (%r14, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Load A[i+1][j]
    mov %r8, %rax
    add $1, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd (%r14, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Load A[i-1][j]
    mov %r8, %rax
    sub $1, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd (%r14, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Multiply by 0.2
    mulsd %xmm0, %xmm1
    
    # Store in B[i][j]
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd %xmm1, (%r15, %rax, 8)
    
    add $1, %r9
    jmp .loop_j_b
    
.next_i_b:
    add $1, %r8
    jmp .loop_i_b
    
.phase2:
    # Second phase: update A from B
    mov $1, %r8            # i = 1
.loop_i_a:
    cmp %r13, %r8
    jge .next_tstep
    sub $2, %r8            # Check if i < n-1
    cmp %r8, %r13
    add $2, %r8
    jle .next_tstep
    
    mov $1, %r9            # j = 1
.loop_j_a:
    cmp %r13, %r9
    jge .next_i_a
    sub $2, %r9            # Check if j < n-1
    cmp %r9, %r13
    add $2, %r9
    jle .next_i_a
    
    # Calculate A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
    
    # Compute indices
    mov %r8, %rax
    imul %r13, %rax        # i * n
    add %r9, %rax          # i*n + j
    
    # Load B[i][j]
    movsd (%r15, %rax, 8), %xmm1
    
    # Load B[i][j-1]
    mov %r9, %rbx
    sub $1, %rbx
    mov %r8, %rax
    imul %r13, %rax
    add %rbx, %rax
    movsd (%r15, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Load B[i][j+1]
    mov %r9, %rbx
    add $1, %rbx
    mov %r8, %rax
    imul %r13, %rax
    add %rbx, %rax
    movsd (%r15, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Load B[i+1][j]
    mov %r8, %rax
    add $1, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd (%r15, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Load B[i-1][j]
    mov %r8, %rax
    sub $1, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd (%r15, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Multiply by 0.2
    mulsd %xmm0, %xmm1
    
    # Store in A[i][j]
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd %xmm1, (%r14, %rax, 8)
    
    add $1, %r9
    jmp .loop_j_a
    
.next_i_a:
    add $1, %r8
    jmp .loop_i_a
    
.next_tstep:
    sub $1, %r12
    jg .tstep_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.const_0_2:
    .double 0.2
