.globl jacobi2d
jacobi2d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Store arguments in registers
    mov %rdi, %r12      # r12 = tsteps
    mov %rsi, %r13      # r13 = n
    mov %rdx, %r14      # r14 = A
    mov %rcx, %r15      # r15 = B
    
    # Check if tsteps <= 0
    test %r12, %r12
    jle .L_exit
    
    # Check if n < 3
    cmp $3, %r13
    jl .L_exit
    
    # Main timestep loop
    xor %rbx, %rbx      # rbx = t
.L_t_loop:
    cmp %r12, %rbx      # Compare t with tsteps
    jge .L_exit         # Jump if t >= tsteps
    
    # ===== First phase: Update B from A =====
    mov $1, %r8         # r8 = i
    lea -2(%r13), %rax  # rax = n - 2
.L_phase1_i_loop:
    cmp %rax, %r8
    jg .L_phase1_i_done
    
    mov $1, %r9         # r9 = j
.L_phase1_j_loop:
    cmp %rax, %r9
    jg .L_phase1_j_done
    
    # Calculate index: i*n + j
    mov %r8, %r10
    imul %r13, %r10
    add %r9, %r10       # r10 = i*n + j
    
    # Load A[i*n + j]
    movsd (%r14,%r10,8), %xmm0
    
    # Load and add A[i*n + j - 1]
    movsd -8(%r14,%r10,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Load and add A[i*n + j + 1]
    movsd 8(%r14,%r10,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Load and add A[(i+1)*n + j]
    mov %r10, %r11
    add %r13, %r11
    movsd (%r14,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Load and add A[(i-1)*n + j]
    mov %r10, %r11
    sub %r13, %r11
    movsd (%r14,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2
    movsd .LC0(%rip), %xmm1
    mulsd %xmm1, %xmm0
    
    # Store in B[i*n + j]
    movsd %xmm0, (%r15,%r10,8)
    
    inc %r9
    jmp .L_phase1_j_loop
    
.L_phase1_j_done:
    inc %r8
    jmp .L_phase1_i_loop
    
.L_phase1_i_done:
    
    # ===== Second phase: Update A from B =====
    mov $1, %r8         # r8 = i
.L_phase2_i_loop:
    cmp %rax, %r8
    jg .L_phase2_i_done
    
    mov $1, %r9         # r9 = j
.L_phase2_j_loop:
    cmp %rax, %r9
    jg .L_phase2_j_done
    
    # Calculate index: i*n + j
    mov %r8, %r10
    imul %r13, %r10
    add %r9, %r10       # r10 = i*n + j
    
    # Load B[i*n + j]
    movsd (%r15,%r10,8), %xmm0
    
    # Load and add B[i*n + j - 1]
    movsd -8(%r15,%r10,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Load and add B[i*n + j + 1]
    movsd 8(%r15,%r10,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Load and add B[(i+1)*n + j]
    mov %r10, %r11
    add %r13, %r11
    movsd (%r15,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Load and add B[(i-1)*n + j]
    mov %r10, %r11
    sub %r13, %r11
    movsd (%r15,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2
    movsd .LC0(%rip), %xmm1
    mulsd %xmm1, %xmm0
    
    # Store in A[i*n + j]
    movsd %xmm0, (%r14,%r10,8)
    
    inc %r9
    jmp .L_phase2_j_loop
    
.L_phase2_j_done:
    inc %r8
    jmp .L_phase2_i_loop
    
.L_phase2_i_done:
    
    inc %rbx
    jmp .L_t_loop
    
.L_exit:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.LC0:
    .double 0.2
