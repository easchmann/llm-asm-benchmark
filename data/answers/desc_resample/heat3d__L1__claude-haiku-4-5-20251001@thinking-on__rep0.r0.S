.globl heat3d
heat3d:
    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments in callee-saved registers
    mov %rdi, %r12      # r12 = tsteps
    mov %rsi, %r13      # r13 = n
    mov %rdx, %r14      # r14 = A
    mov %rcx, %r15      # r15 = B
    
    # Precompute element strides
    mov %r13, %rax
    imul %r13, %rax     # rax = n*n (stride for i dimension)
    mov %rax, %r11      # r11 = n*n
    
    mov %r13, %r10      # r10 = n (stride for j dimension)
    
    # Main loop over tsteps
    xor %rax, %rax      # rax = tstep counter

.tstep_loop:
    cmp %r12, %rax
    jge .all_done
    
    # Pass 1: compute B from A
    mov $1, %rsi        # rsi = i

.loop_i_p1:
    mov %r13, %rcx
    sub $1, %rcx        # rcx = n - 1
    cmp %rcx, %rsi
    jge .end_i_p1
    
    mov $1, %r9         # r9 = j

.loop_j_p1:
    cmp %rcx, %r9
    jge .end_j_p1
    
    mov $1, %rbx        # rbx = k

.loop_k_p1:
    cmp %rcx, %rbx
    jge .end_k_p1
    
    # Compute index = (i*n + j)*n + k (in elements)
    mov %rsi, %rdx
    imul %r13, %rdx     # rdx = i*n
    add %r9, %rdx       # rdx = i*n + j
    imul %r13, %rdx     # rdx = (i*n + j)*n
    add %rbx, %rdx      # rdx = final index

    # Load A[idx]
    movsd (%r14, %rdx, 8), %xmm0
    
    # Load and sum all 6 neighbors
    mov %rdx, %r8
    add %r11, %r8       # idx + n*n
    movsd (%r14, %r8, 8), %xmm1
    
    mov %rdx, %r8
    sub %r11, %r8       # idx - n*n
    movsd (%r14, %r8, 8), %xmm2
    addsd %xmm2, %xmm1
    
    mov %rdx, %r8
    add %r10, %r8       # idx + n
    movsd (%r14, %r8, 8), %xmm2
    addsd %xmm2, %xmm1
    
    mov %rdx, %r8
    sub %r10, %r8       # idx - n
    movsd (%r14, %r8, 8), %xmm2
    addsd %xmm2, %xmm1
    
    mov %rdx, %r8
    add $1, %r8         # idx + 1
    movsd (%r14, %r8, 8), %xmm2
    addsd %xmm2, %xmm1
    
    mov %rdx, %r8
    sub $1, %r8         # idx - 1
    movsd (%r14, %r8, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # xmm1 = sum of 6 neighbors
    # Compute: A[idx] + 0.125 * (neighbors_sum - 6*A[idx])
    movsd const_6(%rip), %xmm2
    mulsd %xmm0, %xmm2  # xmm2 = 6*A[idx]
    subsd %xmm2, %xmm1  # xmm1 = neighbors_sum - 6*A[idx]
    
    movsd const_0125(%rip), %xmm2
    mulsd %xmm2, %xmm1  # xmm1 *= 0.125
    addsd %xmm1, %xmm0  # xmm0 = final result
    
    # Store to B[idx]
    movsd %xmm0, (%r15, %rdx, 8)
    
    inc %rbx
    jmp .loop_k_p1

.end_k_p1:
    inc %r9
    jmp .loop_j_p1

.end_j_p1:
    inc %rsi
    jmp .loop_i_p1

.end_i_p1:
    # Pass 2: compute A from B
    mov $1, %rsi        # rsi = i

.loop_i_p2:
    mov %r13, %rcx
    sub $1, %rcx        # rcx = n - 1
    cmp %rcx, %rsi
    jge .end_i_p2
    
    mov $1, %r9         # r9 = j

.loop_j_p2:
    cmp %rcx, %r9
    jge .end_j_p2
    
    mov $1, %rbx        # rbx = k

.loop_k_p2:
    cmp %rcx, %rbx
    jge .end_k_p2
    
    # Compute index
    mov %rsi, %rdx
    imul %r13, %rdx
    add %r9, %rdx
    imul %r13, %rdx
    add %rbx, %rdx

    # Load B[idx]
    movsd (%r15, %rdx, 8), %xmm0
    
    # Load and sum all 6 neighbors from B
    mov %rdx, %r8
    add %r11, %r8
    movsd (%r15, %r8, 8), %xmm1
    
    mov %rdx, %r8
    sub %r11, %r8
    movsd (%r15, %r8, 8), %xmm2
    addsd %xmm2, %xmm1
    
    mov %rdx, %r8
    add %r10, %r8
    movsd (%r15, %r8, 8), %xmm2
    addsd %xmm2, %xmm1
    
    mov %rdx, %r8
    sub %r10, %r8
    movsd (%r15, %r8, 8), %xmm2
    addsd %xmm2, %xmm1
    
    mov %rdx, %r8
    add $1, %r8
    movsd (%r15, %r8, 8), %xmm2
    addsd %xmm2, %xmm1
    
    mov %rdx, %r8
    sub $1, %r8
    movsd (%r15, %r8, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Compute result
    movsd const_6(%rip), %xmm2
    mulsd %xmm0, %xmm2
    subsd %xmm2, %xmm1
    
    movsd const_0125(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    # Store to A[idx]
    movsd %xmm0, (%r14, %rdx, 8)
    
    inc %rbx
    jmp .loop_k_p2

.end_k_p2:
    inc %r9
    jmp .loop_j_p2

.end_j_p2:
    inc %rsi
    jmp .loop_i_p2

.end_i_p2:
    # Next tstep
    inc %rax
    jmp .tstep_loop

.all_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
const_0125:
    .double 0.125

const_6:
    .double 6.0
