.globl jacobi2d

jacobi2d:
    // Arguments:
    // rdi = tsteps
    // rsi = n
    // rdx = A
    // rcx = B
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    // Save arguments
    mov %rdi, %r12        // r12 = tsteps
    mov %rsi, %r13        // r13 = n
    mov %rdx, %r14        // r14 = A
    mov %rcx, %r15        // r15 = B
    
    // Check tsteps <= 0
    cmp $0, %r12
    jle .done
    
    // Check n <= 2
    cmp $2, %r13
    jle .done
    
    // Precompute 0.2 as a double
    movsd .const_0_2(%rip), %xmm15
    
    xor %rbx, %rbx        // rbx = timestep counter
    
.timestep_loop:
    cmp %r12, %rbx
    jge .done
    
    // First phase: A -> B
    mov $1, %r8           // i = 1
    
.phase1_i_loop:
    cmp %r13, %r8
    jge .phase1_done
    dec %r8
    cmp $1, %r8
    jl .phase1_done
    inc %r8
    
    // For i in [1, n-2]
    mov $1, %r9           // j = 1
    
.phase1_j_loop:
    cmp %r13, %r9
    jge .phase1_i_loop_inc
    dec %r9
    cmp $1, %r9
    jl .phase1_i_loop_inc
    inc %r9
    
    // Compute B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
    
    // Calculate indices
    mov %r8, %rax
    imul %r13, %rax       // i*n
    add %r9, %rax         // i*n + j
    
    // Load A[i][j]
    movsd (%r14,%rax,8), %xmm0
    
    // Load A[i][j-1]
    mov %r9, %r10
    dec %r10
    mov %r8, %r11
    imul %r13, %r11
    add %r10, %r11
    movsd (%r14,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    
    // Load A[i][j+1]
    mov %r9, %r10
    inc %r10
    mov %r8, %r11
    imul %r13, %r11
    add %r10, %r11
    movsd (%r14,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    
    // Load A[i+1][j]
    mov %r8, %r10
    inc %r10
    imul %r13, %r10
    add %r9, %r10
    movsd (%r14,%r10,8), %xmm1
    addsd %xmm1, %xmm0
    
    // Load A[i-1][j]
    mov %r8, %r10
    dec %r10
    imul %r13, %r10
    add %r9, %r10
    movsd (%r14,%r10,8), %xmm1
    addsd %xmm1, %xmm0
    
    // Multiply by 0.2
    mulsd %xmm15, %xmm0
    
    // Store in B[i][j]
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd %xmm0, (%r15,%rax,8)
    
    inc %r9
    jmp .phase1_j_loop
    
.phase1_i_loop_inc:
    inc %r8
    jmp .phase1_i_loop
    
.phase1_done:
    // Second phase: B -> A
    mov $1, %r8           // i = 1
    
.phase2_i_loop:
    cmp %r13, %r8
    jge .phase2_done
    dec %r8
    cmp $1, %r8
    jl .phase2_done
    inc %r8
    
    mov $1, %r9           // j = 1
    
.phase2_j_loop:
    cmp %r13, %r9
    jge .phase2_i_loop_inc
    dec %r9
    cmp $1, %r9
    jl .phase2_i_loop_inc
    inc %r9
    
    // Compute A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
    
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    
    // Load B[i][j]
    movsd (%r15,%rax,8), %xmm0
    
    // Load B[i][j-1]
    mov %r9, %r10
    dec %r10
    mov %r8, %r11
    imul %r13, %r11
    add %r10, %r11
    movsd (%r15,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    
    // Load B[i][j+1]
    mov %r9, %r10
    inc %r10
    mov %r8, %r11
    imul %r13, %r11
    add %r10, %r11
    movsd (%r15,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    
    // Load B[i+1][j]
    mov %r8, %r10
    inc %r10
    imul %r13, %r10
    add %r9, %r10
    movsd (%r15,%r10,8), %xmm1
    addsd %xmm1, %xmm0
    
    // Load B[i-1][j]
    mov %r8, %r10
    dec %r10
    imul %r13, %r10
    add %r9, %r10
    movsd (%r15,%r10,8), %xmm1
    addsd %xmm1, %xmm0
    
    // Multiply by 0.2
    mulsd %xmm15, %xmm0
    
    // Store in A[i][j]
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd %xmm0, (%r14,%rax,8)
    
    inc %r9
    jmp .phase2_j_loop
    
.phase2_i_loop_inc:
    inc %r8
    jmp .phase2_i_loop
    
.phase2_done:
    inc %rbx
    jmp .timestep_loop
    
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
