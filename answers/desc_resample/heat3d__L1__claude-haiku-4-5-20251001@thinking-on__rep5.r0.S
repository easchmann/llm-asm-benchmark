.globl heat3d
.type heat3d, @function

heat3d:
    push %rbp
    mov %rsp, %rbp
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments (System V AMD64 ABI):
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Save in callee-saved registers
    mov %rdi, %r12  # tsteps
    mov %rsi, %r13  # n
    mov %rdx, %r14  # A
    mov %rcx, %r15  # B
    
    # Check preconditions
    cmp $1, %r12
    jl .exit
    cmp $3, %r13
    jl .exit
    
    # Compute n-1 for loop bounds
    mov %r13, %r8
    sub $1, %r8     # r8 = n-1
    
    # Load constants with RIP-relative addressing
    movsd one_eighth(%rip), %xmm15  # 0.125
    movsd six(%rip), %xmm14         # 6.0
    
    # Outer loop: for each time step
    xor %r11, %r11  # r11 = step counter
    
.time_step:
    cmp %r11, %r12
    jle .exit
    
    # Pass 1: Compute B from A
    mov $1, %r9     # i = 1
    
.loop_i_pass1:
    cmp %r8, %r9
    jge .loop_i_pass1_end
    
    mov $1, %r10    # j = 1
    
.loop_j_pass1:
    cmp %r8, %r10
    jge .loop_j_pass1_end
    
    mov $1, %rsi    # k = 1
    
.loop_k_pass1:
    cmp %r8, %rsi
    jge .loop_k_pass1_end
    
    # Compute linear index: idx = (i*n + j)*n + k
    mov %r9, %rax
    imul %r13, %rax      # rax = i*n
    add %r10, %rax       # rax = i*n + j
    imul %r13, %rax      # rax = (i*n + j)*n
    add %rsi, %rax       # rax = (i*n + j)*n + k
    
    # Load center: A[i,j,k]
    movsd (%r14, %rax, 8), %xmm0
    
    # Compute n*n for neighbor offset calculations
    mov %r13, %rdx
    imul %r13, %rdx      # rdx = n*n
    
    # Load A[i+1,j,k]
    mov %rax, %rcx
    add %rdx, %rcx
    movsd (%r14, %rcx, 8), %xmm1
    
    # Load A[i-1,j,k]
    mov %rax, %rcx
    sub %rdx, %rcx
    movsd (%r14, %rcx, 8), %xmm2
    
    # Load A[i,j+1,k]
    mov %rax, %rcx
    add %r13, %rcx
    movsd (%r14, %rcx, 8), %xmm3
    
    # Load A[i,j-1,k]
    mov %rax, %rcx
    sub %r13, %rcx
    movsd (%r14, %rcx, 8), %xmm4
    
    # Load A[i,j,k+1]
    mov %rax, %rcx
    add $1, %rcx
    movsd (%r14, %rcx, 8), %xmm5
    
    # Load A[i,j,k-1]
    mov %rax, %rcx
    sub $1, %rcx
    movsd (%r14, %rcx, 8), %xmm6
    
    # Compute: center + 0.125 * (sum_neighbors - 6*center)
    # Sum all 6 neighbors
    addsd %xmm2, %xmm1  # xmm1 += xmm2
    addsd %xmm4, %xmm3  # xmm3 += xmm4
    addsd %xmm6, %xmm5  # xmm5 += xmm6
    addsd %xmm3, %xmm1  # xmm1 += xmm3
    addsd %xmm5, %xmm1  # xmm1 = sum of all 6 neighbors
    
    # Compute 6 * center
    movsd %xmm0, %xmm2
    mulsd %xmm14, %xmm2  # xmm2 = 6 * center
    
    # Compute neighbors_sum - 6*center
    subsd %xmm2, %xmm1
    
    # Multiply by 0.125
    mulsd %xmm15, %xmm1
    
    # Add center value
    addsd %xmm0, %xmm1
    
    # Store in B[i,j,k]
    movsd %xmm1, (%r15, %rax, 8)
    
    inc %rsi
    jmp .loop_k_pass1
    
.loop_k_pass1_end:
    inc %r10
    jmp .loop_j_pass1
    
.loop_j_pass1_end:
    inc %r9
    jmp .loop_i_pass1
    
.loop_i_pass1_end:
    
    # Pass 2: Compute A from B
    mov $1, %r9     # i = 1
    
.loop_i_pass2:
    cmp %r8, %r9
    jge .loop_i_pass2_end
    
    mov $1, %r10    # j = 1
    
.loop_j_pass2:
    cmp %r8, %r10
    jge .loop_j_pass2_end
    
    mov $1, %rsi    # k = 1
    
.loop_k_pass2:
    cmp %r8, %rsi
    jge .loop_k_pass2_end
    
    # Compute linear index
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %rsi, %rax
    
    # Load center: B[i,j,k]
    movsd (%r15, %rax, 8), %xmm0
    
    # Compute n*n
    mov %r13, %rdx
    imul %r13, %rdx
    
    # Load B[i+1,j,k]
    mov %rax, %rcx
    add %rdx, %rcx
    movsd (%r15, %rcx, 8), %xmm1
    
    # Load B[i-1,j,k]
    mov %rax, %rcx
    sub %rdx, %rcx
    movsd (%r15, %rcx, 8), %xmm2
    
    # Load B[i,j+1,k]
    mov %rax, %rcx
    add %r13, %rcx
    movsd (%r15, %rcx, 8), %xmm3
    
    # Load B[i,j-1,k]
    mov %rax, %rcx
    sub %r13, %rcx
    movsd (%r15, %rcx, 8), %xmm4
    
    # Load B[i,j,k+1]
    mov %rax, %rcx
    add $1, %rcx
    movsd (%r15, %rcx, 8), %xmm5
    
    # Load B[i,j,k-1]
    mov %rax, %rcx
    sub $1, %rcx
    movsd (%r15, %rcx, 8), %xmm6
    
    # Same computation as Pass 1
    addsd %xmm2, %xmm1
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    
    movsd %xmm0, %xmm2
    mulsd %xmm14, %xmm2
    
    subsd %xmm2, %xmm1
    mulsd %xmm15, %xmm1
    addsd %xmm0, %xmm1
    
    # Store in A[i,j,k]
    movsd %xmm1, (%r14, %rax, 8)
    
    inc %rsi
    jmp .loop_k_pass2
    
.loop_k_pass2_end:
    inc %r10
    jmp .loop_j_pass2
    
.loop_j_pass2_end:
    inc %r9
    jmp .loop_i_pass2
    
.loop_i_pass2_end:
    
    # Increment time step counter
    inc %r11
    jmp .time_step
    
.exit:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.data
.align 8
one_eighth:
    .double 0.125
.align 8
six:
    .double 6.0
