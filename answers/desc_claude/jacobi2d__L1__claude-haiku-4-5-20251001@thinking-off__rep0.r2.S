.globl jacobi2d
.text
jacobi2d:
    # Arguments (System V AMD64 ABI):
    # rdi = tsteps
    # rsi = n
    # rdx = A (pointer to double array)
    # rcx = B (pointer to double array)
    
    # Handle edge cases
    cmp $0, %rdi
    je .L_end
    cmp $3, %rsi
    jl .L_end
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # r12 = tsteps
    # r13 = n
    # r14 = A
    # r15 = B
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    
    # r11 = n - 1 (upper bound for loops)
    mov %r13, %r11
    dec %r11
    
    .L_timestep_loop:
    cmp $0, %r12
    je .L_done
    dec %r12
    
    # First phase: A -> B
    # for i = 1 to n-2:
    #   for j = 1 to n-2:
    #     B[i*n+j] = 0.2 * (A[i*n+j] + A[i*n+j-1] + A[i*n+j+1] + A[i*n-n+j] + A[i*n+n+j])
    
    mov $1, %rbx  # i = 1
    
    .L_phase1_i_loop:
    cmp %r11, %rbx
    jge .L_phase1_done
    
    mov $1, %r8   # j = 1
    
    .L_phase1_j_loop:
    cmp %r11, %r8
    jge .L_phase1_i_next
    
    # Calculate index: i*n + j
    mov %rbx, %r9
    imul %r13, %r9
    add %r8, %r9
    
    # Load values from A
    movsd (%r14,%r9,8), %xmm0      # A[i*n+j]
    
    # A[i*n+j-1]
    mov %r9, %r10
    dec %r10
    movsd (%r14,%r10,8), %xmm1
    addsd %xmm1, %xmm0
    
    # A[i*n+j+1]
    mov %r9, %r10
    inc %r10
    movsd (%r14,%r10,8), %xmm1
    addsd %xmm1, %xmm0
    
    # A[i*n-n+j] = A[(i-1)*n+j]
    mov %r9, %r10
    sub %r13, %r10
    movsd (%r14,%r10,8), %xmm1
    addsd %xmm1, %xmm0
    
    # A[i*n+n+j] = A[(i+1)*n+j]
    mov %r9, %r10
    add %r13, %r10
    movsd (%r14,%r10,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2
    movsd .L_factor(%rip), %xmm1
    mulsd %xmm1, %xmm0
    
    # Store in B[i*n+j]
    movsd %xmm0, (%r15,%r9,8)
    
    inc %r8
    jmp .L_phase1_j_loop
    
    .L_phase1_i_next:
    inc %rbx
    jmp .L_phase1_i_loop
    
    .L_phase1_done:
    
    # Second phase: B -> A
    # for i = 1 to n-2:
    #   for j = 1 to n-2:
    #     A[i*n+j] = 0.2 * (B[i*n+j] + B[i*n+j-1] + B[i*n+j+1] + B[i*n-n+j] + B[i*n+n+j])
    
    mov $1, %rbx  # i = 1
    
    .L_phase2_i_loop:
    cmp %r11, %rbx
    jge .L_phase2_done
    
    mov $1, %r8   # j = 1
    
    .L_phase2_j_loop:
    cmp %r11, %r8
    jge .L_phase2_i_next
    
    # Calculate index: i*n + j
    mov %rbx, %r9
    imul %r13, %r9
    add %r8, %r9
    
    # Load values from B
    movsd (%r15,%r9,8), %xmm0      # B[i*n+j]
    
    # B[i*n+j-1]
    mov %r9, %r10
    dec %r10
    movsd (%r15,%r10,8), %xmm1
    addsd %xmm1, %xmm0
    
    # B[i*n+j+1]
    mov %r9, %r10
    inc %r10
    movsd (%r15,%r10,8), %xmm1
    addsd %xmm1, %xmm0
    
    # B[i*n-n+j] = B[(i-1)*n+j]
    mov %r9, %r10
    sub %r13, %r10
    movsd (%r15,%r10,8), %xmm1
    addsd %xmm1, %xmm0
    
    # B[i*n+n+j] = B[(i+1)*n+j]
    mov %r9, %r10
    add %r13, %r10
    movsd (%r15,%r10,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2
    movsd .L_factor(%rip), %xmm1
    mulsd %xmm1, %xmm0
    
    # Store in A[i*n+j]
    movsd %xmm0, (%r14,%r9,8)
    
    inc %r8
    jmp .L_phase2_j_loop
    
    .L_phase2_i_next:
    inc %rbx
    jmp .L_phase2_i_loop
    
    .L_phase2_done:
    jmp .L_timestep_loop
    
    .L_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    
    .L_end:
    ret

.section .rodata
.L_factor:
    .double 0.2
