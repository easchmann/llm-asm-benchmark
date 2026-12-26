.globl heat3d
heat3d:
    # System V x86-64 calling convention:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    push %rbp
    mov %rsp, %rbp
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Store arguments in callee-saved registers
    mov %rdi, %r12       # r12 = tsteps
    mov %rsi, %r13       # r13 = n
    mov %rdx, %r14       # r14 = A
    mov %rcx, %r15       # r15 = B
    
    # Main timestep loop
.tstep_loop:
    test %r12, %r12
    jz .tstep_done
    dec %r12
    
    # r8 = n - 2 (loop limit for interior points)
    mov %r13, %r8
    sub $2, %r8
    
    # Phase 1: Compute B from A
    # for i = 1; i <= n-2; i++
    mov $1, %r9
    
.loop_i:
    cmp %r8, %r9
    jg .loop_i_done
    
    # for j = 1; j <= n-2; j++
    mov $1, %r10
    
.loop_j:
    cmp %r8, %r10
    jg .loop_j_done
    
    # for k = 1; k <= n-2; k++
    mov $1, %r11
    
.loop_k:
    cmp %r8, %r11
    jg .loop_k_done
    
    # Compute index for A[i,j,k]: idx = (i*n + j)*n + k
    mov %r9, %rax
    mov %r13, %rcx
    imul %rcx, %rax      # rax = i*n
    add %r10, %rax       # rax = i*n + j
    imul %rcx, %rax      # rax = (i*n + j)*n
    add %r11, %rax       # rax = (i*n + j)*n + k
    
    # Load A[i,j,k]
    movsd (%r14,%rax,8), %xmm0  # xmm0 = A[i,j,k]
    
    # Initialize sum of 6 neighbors
    xorpd %xmm1, %xmm1  # xmm1 = 0
    
    # Add A[i+1,j,k]
    mov %r9, %rbx
    add $1, %rbx
    mov %r13, %rcx
    imul %rcx, %rbx
    add %r10, %rbx
    imul %rcx, %rbx
    add %r11, %rbx
    addsd (%r14,%rbx,8), %xmm1
    
    # Add A[i-1,j,k]
    mov %r9, %rbx
    sub $1, %rbx
    mov %r13, %rcx
    imul %rcx, %rbx
    add %r10, %rbx
    imul %rcx, %rbx
    add %r11, %rbx
    addsd (%r14,%rbx,8), %xmm1
    
    # Add A[i,j+1,k]
    mov %r9, %rbx
    mov %r13, %rcx
    imul %rcx, %rbx
    mov %r10, %rcx
    add $1, %rcx
    add %rcx, %rbx
    mov %r13, %rcx
    imul %rcx, %rbx
    add %r11, %rbx
    addsd (%r14,%rbx,8), %xmm1
    
    # Add A[i,j-1,k]
    mov %r9, %rbx
    mov %r13, %rcx
    imul %rcx, %rbx
    mov %r10, %rcx
    sub $1, %rcx
    add %rcx, %rbx
    mov %r13, %rcx
    imul %rcx, %rbx
    add %r11, %rbx
    addsd (%r14,%rbx,8), %xmm1
    
    # Add A[i,j,k+1]
    mov %r9, %rbx
    mov %r13, %rcx
    imul %rcx, %rbx
    add %r10, %rbx
    mov %r13, %rcx
    imul %rcx, %rbx
    mov %r11, %rcx
    add $1, %rcx
    add %rcx, %rbx
    addsd (%r14,%rbx,8), %xmm1
    
    # Add A[i,j,k-1]
    mov %r9, %rbx
    mov %r13, %rcx
    imul %rcx, %rbx
    add %r10, %rbx
    mov %r13, %rcx
    imul %rcx, %rbx
    mov %r11, %rcx
    sub $1, %rcx
    add %rcx, %rbx
    addsd (%r14,%rbx,8), %xmm1
    
    # Compute B[i,j,k] = 0.25*A[i,j,k] + 0.125*sum_neighbors
    # (This is equivalent to A + 0.125*(sum - 6*A))
    
    movsd .LC0(%rip), %xmm2  # xmm2 = 0.125
    movsd .LC1(%rip), %xmm3  # xmm3 = 0.25
    
    mulsd %xmm2, %xmm1       # xmm1 = 0.125 * sum_neighbors
    mulsd %xmm3, %xmm0       # xmm0 = 0.25 * A[i,j,k]
    addsd %xmm0, %xmm1       # xmm1 = result
    
    # Store into B[i,j,k]
    mov %r9, %rax
    mov %r13, %rcx
    imul %rcx, %rax
    add %r10, %rax
    imul %rcx, %rax
    add %r11, %rax
    
    movsd %xmm1, (%r15,%rax,8)
    
    inc %r11
    jmp .loop_k
    
.loop_k_done:
    inc %r10
    jmp .loop_j
    
.loop_j_done:
    inc %r9
    jmp .loop_i
    
.loop_i_done:
    
    # Phase 2: Copy B back to A for interior points
    mov $1, %r9
    mov %r13, %r8
    sub $2, %r8
    
.copy_i_loop:
    cmp %r8, %r9
    jg .copy_i_done
    
    mov $1, %r10
    
.copy_j_loop:
    cmp %r8, %r10
    jg .copy_j_done
    
    mov $1, %r11
    
.copy_k_loop:
    cmp %r8, %r11
    jg .copy_k_done
    
    # Compute index
    mov %r9, %rax
    mov %r13, %rcx
    imul %rcx, %rax
    add %r10, %rax
    imul %rcx, %rax
    add %r11, %rax
    
    # Copy B[i,j,k] to A[i,j,k]
    movsd (%r15,%rax,8), %xmm0
    movsd %xmm0, (%r14,%rax,8)
    
    inc %r11
    jmp .copy_k_loop
    
.copy_k_done:
    inc %r10
    jmp .copy_j_loop
    
.copy_j_done:
    inc %r9
    jmp .copy_i_loop
    
.copy_i_done:
    
    # Next timestep
    jmp .tstep_loop
    
.tstep_done:
    # Restore registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.LC0:
    .double 0.125

.LC1:
    .double 0.25
