.globl heat3d
.align 16
heat3d:
    # Arguments (System V x86-64 calling convention):
    # rdi = tsteps
    # rsi = n
    # rdx = A (pointer to double array)
    # rcx = B (pointer to double array)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12        # r12 = tsteps
    mov %rsi, %r13        # r13 = n
    mov %rdx, %r14        # r14 = A
    mov %rcx, %r15        # r15 = B
    
    # Check if tsteps <= 0
    test %r12, %r12
    jle .heat3d_done
    
    # Check if n < 3
    cmp $3, %r13
    jl .heat3d_done
    
    # Precompute n*n for indexing
    mov %r13, %rax
    imul %r13, %rax
    mov %rax, %rbx        # rbx = n*n
    
    # Main loop over timesteps
    xor %r8, %r8          # r8 = timestep counter
    
.heat3d_timestep_loop:
    cmp %r8, %r12
    jle .heat3d_done
    
    # Update B from A (interior points only)
    mov $1, %r9           # r9 = i
    
.heat3d_loop_i:
    cmp %r13, %r9
    jge .heat3d_b_to_a
    
    mov $1, %r10          # r10 = j
    
.heat3d_loop_j:
    cmp %r13, %r10
    jge .heat3d_next_i
    
    mov $1, %r11          # r11 = k
    
.heat3d_loop_k:
    cmp %r13, %r11
    jge .heat3d_next_j
    
    # Calculate indices
    # Current: (i,j,k) -> (i*n + j)*n + k
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    mov %rax, %rcx        # rcx = idx_current
    
    # Load A[i,j,k]
    movsd (%r14,%rcx,8), %xmm0
    
    # Compute second differences along x (i direction)
    # (A[i-1,j,k] - 2*A[i,j,k] + A[i+1,j,k]) * 0.125
    mov %r9, %rax
    sub $1, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r14,%rax,8), %xmm1    # A[i-1,j,k]
    
    mov %r9, %rax
    add $1, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r14,%rax,8), %xmm2    # A[i+1,j,k]
    
    addsd %xmm2, %xmm1
    movsd %xmm0, %xmm2
    addsd %xmm2, %xmm2
    subsd %xmm2, %xmm1
    
    # Compute second differences along y (j direction)
    # (A[i,j-1,k] - 2*A[i,j,k] + A[i,j+1,k]) * 0.125
    mov %r9, %rax
    imul %r13, %rax
    mov %r10, %rdx
    sub $1, %rdx
    add %rdx, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r14,%rax,8), %xmm2    # A[i,j-1,k]
    
    mov %r9, %rax
    imul %r13, %rax
    mov %r10, %rdx
    add $1, %rdx
    add %rdx, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r14,%rax,8), %xmm3    # A[i,j+1,k]
    
    addsd %xmm3, %xmm2
    movsd %xmm0, %xmm3
    addsd %xmm3, %xmm3
    subsd %xmm3, %xmm2
    
    addsd %xmm2, %xmm1
    
    # Compute second differences along z (k direction)
    # (A[i,j,k-1] - 2*A[i,j,k] + A[i,j,k+1]) * 0.125
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    mov %r11, %rdx
    sub $1, %rdx
    add %rdx, %rax
    movsd (%r14,%rax,8), %xmm2    # A[i,j,k-1]
    
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    mov %r11, %rdx
    add $1, %rdx
    add %rdx, %rax
    movsd (%r14,%rax,8), %xmm3    # A[i,j,k+1]
    
    addsd %xmm3, %xmm2
    movsd %xmm0, %xmm3
    addsd %xmm3, %xmm3
    subsd %xmm3, %xmm2
    
    addsd %xmm2, %xmm1
    
    # Multiply by 0.125
    movsd .heat3d_const(%rip), %xmm2
    mulsd %xmm2, %xmm1
    
    # B[i,j,k] = A[i,j,k] + 0.125 * sum_of_differences
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r15,%rcx,8)
    
    inc %r11
    jmp .heat3d_loop_k
    
.heat3d_next_j:
    inc %r10
    jmp .heat3d_loop_j
    
.heat3d_next_i:
    inc %r9
    jmp .heat3d_loop_i
    
    # Update A from B (interior points only)
.heat3d_b_to_a:
    mov $1, %r9           # r9 = i
    
.heat3d_loop_i_ba:
    cmp %r13, %r9
    jge .heat3d_next_timestep
    
    mov $1, %r10          # r10 = j
    
.heat3d_loop_j_ba:
    cmp %r13, %r10
    jge .heat3d_next_i_ba
    
    mov $1, %r11          # r11 = k
    
.heat3d_loop_k_ba:
    cmp %r13, %r11
    jge .heat3d_next_j_ba
    
    # Calculate index: (i*n + j)*n + k
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    mov %rax, %rcx        # rcx = idx_current
    
    # Load B[i,j,k]
    movsd (%r15,%rcx,8), %xmm0
    
    # Compute second differences along x (i direction)
    mov %r9, %rax
    sub $1, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r15,%rax,8), %xmm1    # B[i-1,j,k]
    
    mov %r9, %rax
    add $1, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r15,%rax,8), %xmm2    # B[i+1,j,k]
    
    addsd %xmm2, %xmm1
    movsd %xmm0, %xmm2
    addsd %xmm2, %xmm2
    subsd %xmm2, %xmm1
    
    # Compute second differences along y (j direction)
    mov %r9, %rax
    imul %r13, %rax
    mov %r10, %rdx
    sub $1, %rdx
    add %rdx, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r15,%rax,8), %xmm2    # B[i,j-1,k]
    
    mov %r9, %rax
    imul %r13, %rax
    mov %r10, %rdx
    add $1, %rdx
    add %rdx, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r15,%rax,8), %xmm3    # B[i,j+1,k]
    
    addsd %xmm3, %xmm2
    movsd %xmm0, %xmm3
    addsd %xmm3, %xmm3
    subsd %xmm3, %xmm2
    
    addsd %xmm2, %xmm1
    
    # Compute second differences along z (k direction)
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    mov %r11, %rdx
    sub $1, %rdx
    add %rdx, %rax
    movsd (%r15,%rax,8), %xmm2    # B[i,j,k-1]
    
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    mov %r11, %rdx
    add $1, %rdx
    add %rdx, %rax
    movsd (%r15,%rax,8), %xmm3    # B[i,j,k+1]
    
    addsd %xmm3, %xmm2
    movsd %xmm0, %xmm3
    addsd %xmm3, %xmm3
    subsd %xmm3, %xmm2
    
    addsd %xmm2, %xmm1
    
    # Multiply by 0.125
    movsd .heat3d_const(%rip), %xmm2
    mulsd %xmm2, %xmm1
    
    # A[i,j,k] = B[i,j,k] + 0.125 * sum_of_differences
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r14,%rcx,8)
    
    inc %r11
    jmp .heat3d_loop_k_ba
    
.heat3d_next_j_ba:
    inc %r10
    jmp .heat3d_loop_j_ba
    
.heat3d_next_i_ba:
    inc %r9
    jmp .heat3d_loop_i_ba
    
.heat3d_next_timestep:
    inc %r8
    jmp .heat3d_timestep_loop
    
.heat3d_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.heat3d_const:
    .double 0.125
