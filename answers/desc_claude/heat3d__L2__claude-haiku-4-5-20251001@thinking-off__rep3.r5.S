.globl heat3d
.text
heat3d:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $24, %rsp
    
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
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
    
    # Compute n^2
    mov %r13, %rax
    imul %r13, %rax       # rax = n*n
    mov %rax, -8(%rbp)    # Save n^2
    
    # Main time step loop
    xor %r8, %r8          # r8 = step counter
    
.heat3d_step_loop:
    cmp %r8, %r12
    jge .heat3d_done
    
    # First half: compute B from A
    mov $1, %r9           # i = 1
.heat3d_i_loop_1:
    mov %r13, %rax
    sub $2, %rax
    cmp %r9, %rax
    jl .heat3d_swap_and_continue
    
    mov $1, %r10          # j = 1
.heat3d_j_loop_1:
    mov %r13, %rax
    sub $2, %rax
    cmp %r10, %rax
    jl .heat3d_i_next_1
    
    mov $1, %r11          # k = 1
.heat3d_k_loop_1:
    mov %r13, %rax
    sub $2, %rax
    cmp %r11, %rax
    jl .heat3d_j_next_1
    
    # Compute index: (i*n + j)*n + k
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    
    mov -8(%rbp), %rbx    # rbx = n^2
    
    # Load A[i,j,k]
    movsd (%r14, %rax, 8), %xmm0
    
    # Compute D_i A
    mov %rax, %rcx
    add %rbx, %rcx
    movsd (%r14, %rcx, 8), %xmm2
    
    mov %rax, %rcx
    sub %rbx, %rcx
    movsd (%r14, %rcx, 8), %xmm3
    
    addsd %xmm3, %xmm2
    movsd %xmm0, %xmm1
    addsd %xmm1, %xmm1
    subsd %xmm1, %xmm2     # xmm2 = D_i A
    movsd %xmm2, %xmm4
    
    # Compute D_j A
    mov %rax, %rcx
    add %r13, %rcx
    movsd (%r14, %rcx, 8), %xmm2
    
    mov %rax, %rcx
    sub %r13, %rcx
    movsd (%r14, %rcx, 8), %xmm3
    
    addsd %xmm3, %xmm2
    movsd %xmm0, %xmm1
    addsd %xmm1, %xmm1
    subsd %xmm1, %xmm2     # xmm2 = D_j A
    addsd %xmm2, %xmm4
    
    # Compute D_k A
    mov %rax, %rcx
    add $1, %rcx
    movsd (%r14, %rcx, 8), %xmm2
    
    mov %rax, %rcx
    sub $1, %rcx
    movsd (%r14, %rcx, 8), %xmm3
    
    addsd %xmm3, %xmm2
    movsd %xmm0, %xmm1
    addsd %xmm1, %xmm1
    subsd %xmm1, %xmm2     # xmm2 = D_k A
    addsd %xmm2, %xmm4
    
    # Multiply by 0.125 and add A[i,j,k]
    movsd .LC0(%rip), %xmm1
    mulsd %xmm1, %xmm4
    addsd %xmm0, %xmm4
    
    # Store in B[i,j,k]
    movsd %xmm4, (%r15, %rax, 8)
    
    inc %r11
    jmp .heat3d_k_loop_1
    
.heat3d_j_next_1:
    inc %r10
    jmp .heat3d_j_loop_1
    
.heat3d_i_next_1:
    inc %r9
    jmp .heat3d_i_loop_1
    
.heat3d_swap_and_continue:
    # Swap A and B pointers
    mov %r14, %rcx
    mov %r15, %r14
    mov %rcx, %r15
    
    # Second half: compute A from B (which are now swapped)
    mov $1, %r9           # i = 1
.heat3d_i_loop_2:
    mov %r13, %rax
    sub $2, %rax
    cmp %r9, %rax
    jl .heat3d_step_increment
    
    mov $1, %r10          # j = 1
.heat3d_j_loop_2:
    mov %r13, %rax
    sub $2, %rax
    cmp %r10, %rax
    jl .heat3d_i_next_2
    
    mov $1, %r11          # k = 1
.heat3d_k_loop_2:
    mov %r13, %rax
    sub $2, %rax
    cmp %r11, %rax
    jl .heat3d_j_next_2
    
    # Compute index: (i*n + j)*n + k
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    
    mov -8(%rbp), %rbx    # rbx = n^2
    
    # Load B[i,j,k] (which is now at r14)
    movsd (%r14, %rax, 8), %xmm0
    
    # Compute D_i B
    mov %rax, %rcx
    add %rbx, %rcx
    movsd (%r14, %rcx, 8), %xmm2
    
    mov %rax, %rcx
    sub %rbx, %rcx
    movsd (%r14, %rcx, 8), %xmm3
    
    addsd %xmm3, %xmm2
    movsd %xmm0, %xmm1
    addsd %xmm1, %xmm1
    subsd %xmm1, %xmm2
    movsd %xmm2, %xmm4
    
    # Compute D_j B
    mov %rax, %rcx
    add %r13, %rcx
    movsd (%r14, %rcx, 8), %xmm2
    
    mov %rax, %rcx
    sub %r13, %rcx
    movsd (%r14, %rcx, 8), %xmm3
    
    addsd %xmm3, %xmm2
    movsd %xmm0, %xmm1
    addsd %xmm1, %xmm1
    subsd %xmm1, %xmm2
    addsd %xmm2, %xmm4
    
    # Compute D_k B
    mov %rax, %rcx
    add $1, %rcx
    movsd (%r14, %rcx, 8), %xmm2
    
    mov %rax, %rcx
    sub $1, %rcx
    movsd (%r14, %rcx, 8), %xmm3
    
    addsd %xmm3, %xmm2
    movsd %xmm0, %xmm1
    addsd %xmm1, %xmm1
    subsd %xmm1, %xmm2
    addsd %xmm2, %xmm4
    
    # Multiply by 0.125 and add B[i,j,k]
    movsd .LC0(%rip), %xmm1
    mulsd %xmm1, %xmm4
    addsd %xmm0, %xmm4
    
    # Store in A[i,j,k] (which is now at r15)
    movsd %xmm4, (%r15, %rax, 8)
    
    inc %r11
    jmp .heat3d_k_loop_2
    
.heat3d_j_next_2:
    inc %r10
    jmp .heat3d_j_loop_2
    
.heat3d_i_next_2:
    inc %r9
    jmp .heat3d_i_loop_2
    
.heat3d_step_increment:
    # Swap back so r14 = A, r15 = B for next iteration
    mov %r14, %rcx
    mov %r15, %r14
    mov %rcx, %r15
    
    inc %r8
    jmp .heat3d_step_loop
    
.heat3d_done:
    add $24, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    
.section .rodata
.LC0:
    .double 0.125
