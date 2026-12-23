.section .rodata
.align 8
constant_0_125:
    .double 0.125
constant_0_25:
    .double 0.25

.text
.globl heat3d
.type heat3d, @function
heat3d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Save registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, %r12       # r12 = tsteps
    mov %rsi, %r13      # r13 = n
    mov %rdx, %r14      # r14 = A
    mov %rcx, %r15      # r15 = B
    
    # Check if tsteps <= 0
    cmp $0, %r12
    jle .done_pop
    
    # Precompute n*n
    mov %r13, %r10
    imul %r13, %r10     # r10 = n*n
    
    # Main timestep loop
.loop_tsteps:
    # First phase: compute B from A
    mov $1, %r9         # i = 1
.loop_i_1:
    # Check if i < n-1
    mov %r13, %rax
    sub $1, %rax        # rax = n-1
    cmp %rax, %r9
    jge .after_phase1
    
    mov $1, %r8         # j = 1
.loop_j_1:
    mov %r13, %rax
    sub $1, %rax
    cmp %rax, %r8
    jge .next_i_1
    
    mov $1, %r11        # k = 1
.loop_k_1:
    mov %r13, %rax
    sub $1, %rax
    cmp %rax, %r11
    jge .next_j_1
    
    # Compute B[i,j,k] from A
    # base_index = (i*n + j)*n + k
    mov %r9, %rbx
    imul %r13, %rbx      # rbx = i*n
    add %r8, %rbx        # rbx = i*n + j
    imul %r13, %rbx      # rbx = (i*n + j)*n
    add %r11, %rbx       # rbx = base_index
    
    # Load A[center]
    movsd (%r14, %rbx, 8), %xmm0
    
    # Load neighbors
    mov %rbx, %rcx
    add %r10, %rcx
    movsd (%r14, %rcx, 8), %xmm1  # A[i+1,j,k]
    
    mov %rbx, %rcx
    sub %r10, %rcx
    movsd (%r14, %rcx, 8), %xmm2  # A[i-1,j,k]
    
    mov %rbx, %rcx
    add %r13, %rcx
    movsd (%r14, %rcx, 8), %xmm3  # A[i,j+1,k]
    
    mov %rbx, %rcx
    sub %r13, %rcx
    movsd (%r14, %rcx, 8), %xmm4  # A[i,j-1,k]
    
    lea 1(%rbx), %rcx
    movsd (%r14, %rcx, 8), %xmm5  # A[i,j,k+1]
    
    lea -1(%rbx), %rcx
    movsd (%r14, %rcx, 8), %xmm6  # A[i,j,k-1]
    
    # Compute sum of neighbors
    addsd %xmm2, %xmm1      # xmm1 = A[i+1] + A[i-1]
    addsd %xmm4, %xmm3      # xmm3 = A[j+1] + A[j-1]
    addsd %xmm6, %xmm5      # xmm5 = A[k+1] + A[k-1]
    
    addsd %xmm3, %xmm1      # xmm1 += xmm3
    addsd %xmm5, %xmm1      # xmm1 = sum of all neighbors
    
    # Compute result = 0.125 * sum + 0.25 * center
    movsd constant_0_125(%rip), %xmm2
    movsd constant_0_25(%rip), %xmm3
    
    mulsd %xmm2, %xmm1      # xmm1 = 0.125 * sum
    mulsd %xmm3, %xmm0      # xmm0 = 0.25 * center
    addsd %xmm0, %xmm1      # xmm1 = result
    
    # Store B[i,j,k]
    movsd %xmm1, (%r15, %rbx, 8)
    
    inc %r11
    jmp .loop_k_1
    
.next_j_1:
    inc %r8
    jmp .loop_j_1
    
.next_i_1:
    inc %r9
    jmp .loop_i_1
    
.after_phase1:
    # Second phase: compute A from B
    mov $1, %r9         # i = 1
.loop_i_2:
    mov %r13, %rax
    sub $1, %rax
    cmp %rax, %r9
    jge .after_phase2
    
    mov $1, %r8         # j = 1
.loop_j_2:
    mov %r13, %rax
    sub $1, %rax
    cmp %rax, %r8
    jge .next_i_2
    
    mov $1, %r11        # k = 1
.loop_k_2:
    mov %r13, %rax
    sub $1, %rax
    cmp %rax, %r11
    jge .next_j_2
    
    # Compute A[i,j,k] from B
    # base_index = (i*n + j)*n + k
    mov %r9, %rbx
    imul %r13, %rbx      # rbx = i*n
    add %r8, %rbx        # rbx = i*n + j
    imul %r13, %rbx      # rbx = (i*n + j)*n
    add %r11, %rbx       # rbx = base_index
    
    # Load B[center]
    movsd (%r15, %rbx, 8), %xmm0
    
    # Load neighbors
    mov %rbx, %rcx
    add %r10, %rcx
    movsd (%r15, %rcx, 8), %xmm1  # B[i+1,j,k]
    
    mov %rbx, %rcx
    sub %r10, %rcx
    movsd (%r15, %rcx, 8), %xmm2  # B[i-1,j,k]
    
    mov %rbx, %rcx
    add %r13, %rcx
    movsd (%r15, %rcx, 8), %xmm3  # B[i,j+1,k]
    
    mov %rbx, %rcx
    sub %r13, %rcx
    movsd (%r15, %rcx, 8), %xmm4  # B[i,j-1,k]
    
    lea 1(%rbx), %rcx
    movsd (%r15, %rcx, 8), %xmm5  # B[i,j,k+1]
    
    lea -1(%rbx), %rcx
    movsd (%r15, %rcx, 8), %xmm6  # B[i,j,k-1]
    
    # Compute sum of neighbors
    addsd %xmm2, %xmm1      # xmm1 = B[i+1] + B[i-1]
    addsd %xmm4, %xmm3      # xmm3 = B[j+1] + B[j-1]
    addsd %xmm6, %xmm5      # xmm5 = B[k+1] + B[k-1]
    
    addsd %xmm3, %xmm1      # xmm1 += xmm3
    addsd %xmm5, %xmm1      # xmm1 = sum of all neighbors
    
    # Compute result = 0.125 * sum + 0.25 * center
    movsd constant_0_125(%rip), %xmm2
    movsd constant_0_25(%rip), %xmm3
    
    mulsd %xmm2, %xmm1      # xmm1 = 0.125 * sum
    mulsd %xmm3, %xmm0      # xmm0 = 0.25 * center
    addsd %xmm0, %xmm1      # xmm1 = result
    
    # Store A[i,j,k]
    movsd %xmm1, (%r14, %rbx, 8)
    
    inc %r11
    jmp .loop_k_2
    
.next_j_2:
    inc %r8
    jmp .loop_j_2
    
.next_i_2:
    inc %r9
    jmp .loop_i_2
    
.after_phase2:
    dec %r12
    jnz .loop_tsteps
    
.done_pop:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
