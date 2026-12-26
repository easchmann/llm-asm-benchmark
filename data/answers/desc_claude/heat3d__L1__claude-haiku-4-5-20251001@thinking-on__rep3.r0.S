.globl heat3d
heat3d:
    push %rbp
    mov %rsp, %rbp
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments
    mov %rdi, %r12   # tsteps
    mov %rsi, %r13   # n
    mov %rdx, %r14   # A
    mov %rcx, %r15   # B
    
    # Precompute n - 2 for loop bounds
    mov %r13, %r11
    sub $2, %r11     # r11 = n - 2
    
    # Load constant 0.125 into xmm10
    movsd .const_0125(%rip), %xmm10
    
    # Check if tsteps == 0
    test %r12, %r12
    jz .heat3d_end
    
.heat3d_tsteps_loop:
    # Phase 1: Compute B from A
    mov $1, %rbx    # i = 1
    
.heat3d_i_loop_1:
    cmp %r11, %rbx
    jg .heat3d_phase2
    
    mov $1, %r8     # j = 1
    
.heat3d_j_loop_1:
    cmp %r11, %r8
    jg .heat3d_i_next_1
    
    mov $1, %r9     # k = 1
    
.heat3d_k_loop_1:
    cmp %r11, %r9
    jg .heat3d_j_next_1
    
    # Compute index = (i*n + j)*n + k and load A[i][j][k]
    mov %rbx, %rax
    imul %r13, %rax
    add %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd (%r14, %rax, 8), %xmm0   # A[i][j][k]
    
    # Load A[i+1][j][k]
    mov %rbx, %rcx
    add $1, %rcx
    mov %rcx, %rax
    imul %r13, %rax
    add %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd (%r14, %rax, 8), %xmm1
    
    # Load A[i-1][j][k]
    mov %rbx, %rcx
    sub $1, %rcx
    mov %rcx, %rax
    imul %r13, %rax
    add %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd (%r14, %rax, 8), %xmm2
    
    # Load A[i][j+1][k]
    mov %r8, %rcx
    add $1, %rcx
    mov %rbx, %rax
    imul %r13, %rax
    add %rcx, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd (%r14, %rax, 8), %xmm3
    
    # Load A[i][j-1][k]
    mov %r8, %rcx
    sub $1, %rcx
    mov %rbx, %rax
    imul %r13, %rax
    add %rcx, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd (%r14, %rax, 8), %xmm4
    
    # Load A[i][j][k+1]
    mov %r9, %rcx
    add $1, %rcx
    mov %rbx, %rax
    imul %r13, %rax
    add %r8, %rax
    imul %r13, %rax
    add %rcx, %rax
    movsd (%r14, %rax, 8), %xmm5
    
    # Load A[i][j][k-1]
    mov %r9, %rcx
    sub $1, %rcx
    mov %rbx, %rax
    imul %r13, %rax
    add %r8, %rax
    imul %r13, %rax
    add %rcx, %rax
    movsd (%r14, %rax, 8), %xmm6
    
    # Compute laplacian in i: 0.125 * (A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k])
    addsd %xmm2, %xmm1
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    subsd %xmm7, %xmm1
    mulsd %xmm10, %xmm1
    
    # Compute laplacian in j: 0.125 * (A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k])
    addsd %xmm4, %xmm3
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    subsd %xmm7, %xmm3
    mulsd %xmm10, %xmm3
    
    # Compute laplacian in k: 0.125 * (A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1])
    addsd %xmm6, %xmm5
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    subsd %xmm7, %xmm5
    mulsd %xmm10, %xmm5
    
    # Sum: A[i][j][k] + lap_i + lap_j + lap_k
    addsd %xmm1, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm5, %xmm0
    
    # Store in B[i][j][k]
    mov %rbx, %rax
    imul %r13, %rax
    add %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd %xmm0, (%r15, %rax, 8)
    
    inc %r9
    jmp .heat3d_k_loop_1
    
.heat3d_j_next_1:
    inc %r8
    jmp .heat3d_j_loop_1
    
.heat3d_i_next_1:
    inc %rbx
    jmp .heat3d_i_loop_1
    
.heat3d_phase2:
    # Phase 2: Compute A from B
    mov $1, %rbx
    
.heat3d_i_loop_2:
    cmp %r11, %rbx
    jg .heat3d_tsteps_dec
    
    mov $1, %r8
    
.heat3d_j_loop_2:
    cmp %r11, %r8
    jg .heat3d_i_next_2
    
    mov $1, %r9
    
.heat3d_k_loop_2:
    cmp %r11, %r9
    jg .heat3d_j_next_2
    
    # Load B[i][j][k]
    mov %rbx, %rax
    imul %r13, %rax
    add %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd (%r15, %rax, 8), %xmm0
    
    # Load B[i+1][j][k]
    mov %rbx, %rcx
    add $1, %rcx
    mov %rcx, %rax
    imul %r13, %rax
    add %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd (%r15, %rax, 8), %xmm1
    
    # Load B[i-1][j][k]
    mov %rbx, %rcx
    sub $1, %rcx
    mov %rcx, %rax
    imul %r13, %rax
    add %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd (%r15, %rax, 8), %xmm2
    
    # Load B[i][j+1][k]
    mov %r8, %rcx
    add $1, %rcx
    mov %rbx, %rax
    imul %r13, %rax
    add %rcx, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd (%r15, %rax, 8), %xmm3
    
    # Load B[i][j-1][k]
    mov %r8, %rcx
    sub $1, %rcx
    mov %rbx, %rax
    imul %r13, %rax
    add %rcx, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd (%r15, %rax, 8), %xmm4
    
    # Load B[i][j][k+1]
    mov %r9, %rcx
    add $1, %rcx
    mov %rbx, %rax
    imul %r13, %rax
    add %r8, %rax
    imul %r13, %rax
    add %rcx, %rax
    movsd (%r15, %rax, 8), %xmm5
    
    # Load B[i][j][k-1]
    mov %r9, %rcx
    sub $1, %rcx
    mov %rbx, %rax
    imul %r13, %rax
    add %r8, %rax
    imul %r13, %rax
    add %rcx, %rax
    movsd (%r15, %rax, 8), %xmm6
    
    # Compute laplacians (same as phase 1)
    addsd %xmm2, %xmm1
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    subsd %xmm7, %xmm1
    mulsd %xmm10, %xmm1
    
    addsd %xmm4, %xmm3
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    subsd %xmm7, %xmm3
    mulsd %xmm10, %xmm3
    
    addsd %xmm6, %xmm5
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    subsd %xmm7, %xmm5
    mulsd %xmm10, %xmm5
    
    # Sum
    addsd %xmm1, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm5, %xmm0
    
    # Store in A[i][j][k]
    mov %rbx, %rax
    imul %r13, %rax
    add %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd %xmm0, (%r14, %rax, 8)
    
    inc %r9
    jmp .heat3d_k_loop_2
    
.heat3d_j_next_2:
    inc %r8
    jmp .heat3d_j_loop_2
    
.heat3d_i_next_2:
    inc %rbx
    jmp .heat3d_i_loop_2
    
.heat3d_tsteps_dec:
    dec %r12
    jnz .heat3d_tsteps_loop
    
.heat3d_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.const_0125:
    .double 0.125
