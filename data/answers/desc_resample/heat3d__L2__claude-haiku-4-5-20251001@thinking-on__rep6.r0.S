.globl heat3d

.text

heat3d:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12              # r12 = tsteps
    mov %rsi, %r13              # r13 = n
    mov %rdx, %r14              # r14 = A
    mov %rcx, %r15              # r15 = B
    
    # Compute strides in bytes
    mov %r13, %r8
    shl $3, %r8                 # r8 = n * 8
    
    mov %r13, %r9
    imul %r13, %r9
    shl $3, %r9                 # r9 = n * n * 8
    
    xor %ebx, %ebx              # ebx = step
    
.step_loop:
    cmp %ebx, %r12d
    jge .all_steps_done
    
    # First sub-loop: A -> B
    mov $1, %r10d               # r10d = i
    
.i_loop_ab:
    mov %r10d, %eax
    inc %eax
    cmp %eax, %r13d
    jge .i_loop_ab_done
    
    mov $1, %r11d               # r11d = j
    
.j_loop_ab:
    mov %r11d, %eax
    inc %eax
    cmp %eax, %r13d
    jge .j_loop_ab_done
    
    mov $1, %ecx                # ecx = k
    
.k_loop_ab:
    mov %ecx, %eax
    inc %eax
    cmp %eax, %r13d
    jge .k_loop_ab_done
    
    # Compute index = (i*n + j)*n + k
    mov %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    imul %r13, %rax
    add %rcx, %rax
    shl $3, %rax                # rax = byte offset
    
    # Compute base address in rsi
    mov %r14, %rsi
    add %rax, %rsi              # rsi = r14 + byte_offset
    
    # Load A[i,j,k] and neighbors
    movsd (%rsi), %xmm0         # A[i,j,k]
    movsd (%rsi, %r9), %xmm1    # A[i+1,j,k]
    
    mov %rsi, %rdx
    sub %r9, %rdx
    movsd (%rdx), %xmm2         # A[i-1,j,k]
    
    movsd (%rsi, %r8), %xmm3    # A[i,j+1,k]
    
    mov %rsi, %rdx
    sub %r8, %rdx
    movsd (%rdx), %xmm4         # A[i,j-1,k]
    
    movsd 8(%rsi), %xmm5        # A[i,j,k+1]
    movsd -8(%rsi), %xmm6       # A[i,j,k-1]
    
    # Compute D_i = A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
    movsd %xmm0, %xmm7
    addsd %xmm7, %xmm7          # 2*A[i,j,k]
    addsd %xmm2, %xmm1          # A[i+1,j,k] + A[i-1,j,k]
    subsd %xmm7, %xmm1          # D_i in xmm1
    
    # Compute D_j = A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
    movsd %xmm0, %xmm7
    addsd %xmm7, %xmm7
    addsd %xmm4, %xmm3
    subsd %xmm7, %xmm3          # D_j in xmm3
    
    # Compute D_k = A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
    movsd %xmm0, %xmm7
    addsd %xmm7, %xmm7
    addsd %xmm6, %xmm5
    subsd %xmm7, %xmm5          # D_k in xmm5
    
    # Sum derivatives: D_i + D_j + D_k
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    
    # B[i,j,k] = A[i,j,k] + 0.125 * sum
    movsd one_eighth(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm0, %xmm1
    
    # Store in B
    mov %r15, %rsi
    add %rax, %rsi
    movsd %xmm1, (%rsi)
    
    inc %ecx
    jmp .k_loop_ab
    
.k_loop_ab_done:
    inc %r11d
    jmp .j_loop_ab
    
.j_loop_ab_done:
    inc %r10d
    jmp .i_loop_ab
    
.i_loop_ab_done:
    
    # Second sub-loop: B -> A
    mov $1, %r10d
    
.i_loop_ba:
    mov %r10d, %eax
    inc %eax
    cmp %eax, %r13d
    jge .i_loop_ba_done
    
    mov $1, %r11d
    
.j_loop_ba:
    mov %r11d, %eax
    inc %eax
    cmp %eax, %r13d
    jge .j_loop_ba_done
    
    mov $1, %ecx
    
.k_loop_ba:
    mov %ecx, %eax
    inc %eax
    cmp %eax, %r13d
    jge .k_loop_ba_done
    
    # Compute index
    mov %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    imul %r13, %rax
    add %rcx, %rax
    shl $3, %rax
    
    # Compute base address
    mov %r15, %rsi
    add %rax, %rsi
    
    # Load B[i,j,k] and neighbors
    movsd (%rsi), %xmm0
    movsd (%rsi, %r9), %xmm1
    
    mov %rsi, %rdx
    sub %r9, %rdx
    movsd (%rdx), %xmm2
    
    movsd (%rsi, %r8), %xmm3
    
    mov %rsi, %rdx
    sub %r8, %rdx
    movsd (%rdx), %xmm4
    
    movsd 8(%rsi), %xmm5
    movsd -8(%rsi), %xmm6
    
    # Compute Laplacian in B
    movsd %xmm0, %xmm7
    addsd %xmm7, %xmm7
    addsd %xmm2, %xmm1
    subsd %xmm7, %xmm1
    
    movsd %xmm0, %xmm7
    addsd %xmm7, %xmm7
    addsd %xmm4, %xmm3
    subsd %xmm7, %xmm3
    
    movsd %xmm0, %xmm7
    addsd %xmm7, %xmm7
    addsd %xmm6, %xmm5
    subsd %xmm7, %xmm5
    
    # Sum
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    
    # A[i,j,k] = B[i,j,k] + 0.125 * sum
    movsd one_eighth(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm0, %xmm1
    
    # Store in A
    mov %r14, %rsi
    add %rax, %rsi
    movsd %xmm1, (%rsi)
    
    inc %ecx
    jmp .k_loop_ba
    
.k_loop_ba_done:
    inc %r11d
    jmp .j_loop_ba
    
.j_loop_ba_done:
    inc %r10d
    jmp .i_loop_ba
    
.i_loop_ba_done:
    
    inc %ebx
    jmp .step_loop
    
.all_steps_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
one_eighth:
    .double 0.125
