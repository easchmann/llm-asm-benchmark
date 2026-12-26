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
    sub $16, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12        # r12 = tsteps
    mov %rsi, %r13        # r13 = n
    mov %rdx, %r14        # r14 = A
    mov %rcx, %r15        # r15 = B
    
    # Check if tsteps <= 0 or n < 3
    test %r12, %r12
    jle .heat3d_done
    cmp $3, %r13
    jl .heat3d_done
    
    # Precompute n and n*n
    mov %r13, %rax
    imul %r13, %rax
    mov %rax, -8(%rbp)    # save n*n on stack
    
    # Main loop over timesteps
    xor %r8, %r8          # r8 = timestep counter
    
.heat3d_timestep_loop:
    cmp %r8, %r12
    jle .heat3d_done
    
    # Update B from A
    mov $1, %r9           # r9 = i
    
.heat3d_loop_i:
    lea -1(%r13), %rax    # rax = n-1
    cmp %rax, %r9
    jge .heat3d_swap_arrays
    
    mov $1, %r10          # r10 = j
    
.heat3d_loop_j:
    cmp %rax, %r10
    jge .heat3d_next_i
    
    mov $1, %r11          # r11 = k
    
.heat3d_loop_k:
    cmp %rax, %r11
    jge .heat3d_next_j
    
    # Calculate index: idx = (i*n + j)*n + k
    mov %r9, %rbx
    imul %r13, %rbx       # rbx = i*n
    add %r10, %rbx        # rbx = i*n + j
    imul %r13, %rbx       # rbx = (i*n + j)*n
    add %r11, %rbx        # rbx = (i*n + j)*n + k
    
    # Load A[i,j,k]
    movsd (%r14,%rbx,8), %xmm7   # xmm7 = A[i,j,k]
    
    # Initialize sum for differences
    xorpd %xmm0, %xmm0
    
    # X-direction: A[i-1,j,k] - 2*A[i,j,k] + A[i+1,j,k]
    mov %r9, %rax
    sub $1, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r14,%rax,8), %xmm1
    
    mov %r9, %rax
    add $1, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r14,%rax,8), %xmm2
    
    addsd %xmm2, %xmm1
    movsd %xmm7, %xmm2
    mulsd .heat3d_const_2(%rip), %xmm2
    subsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    # Y-direction: A[i,j-1,k] - 2*A[i,j,k] + A[i,j+1,k]
    mov %r9, %rax
    imul %r13, %rax
    mov %r10, %rcx
    sub $1, %rcx
    add %rcx, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r14,%rax,8), %xmm1
    
    mov %r9, %rax
    imul %r13, %rax
    mov %r10, %rcx
    add $1, %rcx
    add %rcx, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r14,%rax,8), %xmm2
    
    addsd %xmm2, %xmm1
    movsd %xmm7, %xmm2
    mulsd .heat3d_const_2(%rip), %xmm2
    subsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    # Z-direction: A[i,j,k-1] - 2*A[i,j,k] + A[i,j,k+1]
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    mov %r11, %rcx
    sub $1, %rcx
    add %rcx, %rax
    movsd (%r14,%rax,8), %xmm1
    
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    mov %r11, %rcx
    add $1, %rcx
    add %rcx, %rax
    movsd (%r14,%rax,8), %xmm2
    
    addsd %xmm2, %xmm1
    movsd %xmm7, %xmm2
    mulsd .heat3d_const_2(%rip), %xmm2
    subsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply sum by 0.125
    mulsd .heat3d_const(%rip), %xmm0
    
    # B[i,j,k] = A[i,j,k] + 0.125 * sum
    addsd %xmm7, %xmm0
    movsd %xmm0, (%r15,%rbx,8)
    
    inc %r11
    jmp .heat3d_loop_k
    
.heat3d_next_j:
    inc %r10
    jmp .heat3d_loop_j
    
.heat3d_next_i:
    inc %r9
    jmp .heat3d_loop_i
    
    # Update A from B
.heat3d_swap_arrays:
    mov $1, %r9           # r9 = i
    lea -1(%r13), %rax    # rax = n-1
    
.heat3d_loop_i_ba:
    cmp %rax, %r9
    jge .heat3d_next_timestep
    
    mov $1, %r10          # r10 = j
    
.heat3d_loop_j_ba:
    cmp %rax, %r10
    jge .heat3d_next_i_ba
    
    mov $1, %r11          # r11 = k
    
.heat3d_loop_k_ba:
    cmp %rax, %r11
    jge .heat3d_next_j_ba
    
    # Calculate index
    mov %r9, %rbx
    imul %r13, %rbx
    add %r10, %rbx
    imul %r13, %rbx
    add %r11, %rbx
    
    # Load B[i,j,k]
    movsd (%r15,%rbx,8), %xmm7
    
    # Initialize sum
    xorpd %xmm0, %xmm0
    
    # X-direction: B[i-1,j,k] - 2*B[i,j,k] + B[i+1,j,k]
    mov %r9, %rcx
    sub $1, %rcx
    imul %r13, %rcx
    add %r10, %rcx
    imul %r13, %rcx
    add %r11, %rcx
    movsd (%r15,%rcx,8), %xmm1
    
    mov %r9, %rcx
    add $1, %rcx
    imul %r13, %rcx
    add %r10, %rcx
    imul %r13, %rcx
    add %r11, %rcx
    movsd (%r15,%rcx,8), %xmm2
    
    addsd %xmm2, %xmm1
    movsd %xmm7, %xmm2
    mulsd .heat3d_const_2(%rip), %xmm2
    subsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    # Y-direction: B[i,j-1,k] - 2*B[i,j,k] + B[i,j+1,k]
    mov %r9, %rcx
    imul %r13, %rcx
    mov %r10, %rdx
    sub $1, %rdx
    add %rdx, %rcx
    imul %r13, %rcx
    add %r11, %rcx
    movsd (%r15,%rcx,8), %xmm1
    
    mov %r9, %rcx
    imul %r13, %rcx
    mov %r10, %rdx
    add $1, %rdx
    add %rdx, %rcx
    imul %r13, %rcx
    add %r11, %rcx
    movsd (%r15,%rcx,8), %xmm2
    
    addsd %xmm2, %xmm1
    movsd %xmm7, %xmm2
    mulsd .heat3d_const_2(%rip), %xmm2
    subsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    # Z-direction: B[i,j,k-1] - 2*B[i,j,k] + B[i,j,k+1]
    mov %r9, %rcx
    imul %r13, %rcx
    add %r10, %rcx
    imul %r13, %rcx
    mov %r11, %rdx
    sub $1, %rdx
    add %rdx, %rcx
    movsd (%r15,%rcx,8), %xmm1
    
    mov %r9, %rcx
    imul %r13, %rcx
    add %r10, %rcx
    imul %r13, %rcx
    mov %r11, %rdx
    add $1, %rdx
    add %rdx, %rcx
    movsd (%r15,%rcx,8), %xmm2
    
    addsd %xmm2, %xmm1
    movsd %xmm7, %xmm2
    mulsd .heat3d_const_2(%rip), %xmm2
    subsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 0.125
    mulsd .heat3d_const(%rip), %xmm0
    
    # A[i,j,k] = B[i,j,k] + 0.125 * sum
    addsd %xmm7, %xmm0
    movsd %xmm0, (%r14,%rbx,8)
    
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
    add $16, %rsp
    pop %rbp
    ret

.section .rodata
.align 8
.heat3d_const:
    .double 0.125
.heat3d_const_2:
    .double 2.0
