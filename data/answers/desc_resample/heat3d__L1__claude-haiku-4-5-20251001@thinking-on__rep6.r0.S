.data
.align 8
const_0_25:
    .double 0.25
const_0_125:
    .double 0.125

.text
.globl heat3d

heat3d:
    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12  # r12 = tsteps
    mov %rsi, %r13  # r13 = n
    mov %rdx, %r14  # r14 = A
    mov %rcx, %r15  # r15 = B
    
    # Precompute n*n stride
    mov %r13, %rbx
    imul %r13, %rbx  # rbx = n*n
    
    test %r12, %r12
    jz .exit
    
    # Load constants
    lea const_0_25(%rip), %rax
    movsd (%rax), %xmm15  # 0.25
    lea const_0_125(%rip), %rax
    movsd (%rax), %xmm14  # 0.125
    
    # Precompute loop limit (n-2)
    mov %r13, %r11
    sub $2, %r11
    
.tstep_loop:
    # Phase 1: B <- f(A)
    mov $1, %r8  # i = 1
    
.loop_i_1:
    cmp %r11, %r8
    jg .end_i_1
    
    # Compute i*n*n
    mov %r8, %rax
    imul %r13, %rax  # rax = i*n
    imul %r13, %rax  # rax = i*n*n
    
    mov $1, %r9  # j = 1
    
.loop_j_1:
    cmp %r11, %r9
    jg .end_j_1
    
    # Compute (i*n+j)*n
    mov %rax, %r10
    mov %r9, %rdx
    imul %r13, %rdx
    add %rdx, %r10
    
    mov $1, %rcx  # k = 1
    
.loop_k_1:
    cmp %r11, %rcx
    jg .end_k_1
    
    # Current index: (i*n+j)*n + k
    mov %r10, %rdx
    add %rcx, %rdx
    
    # Load center
    movsd (%r14, %rdx, 8), %xmm0
    
    # Load k-1 and k+1 neighbors
    movsd -8(%r14, %rdx, 8), %xmm1   # k-1
    movsd 8(%r14, %rdx, 8), %xmm2    # k+1
    
    # Load j-1 neighbor
    mov %rdx, %rsi
    sub %r13, %rsi
    movsd (%r14, %rsi, 8), %xmm3
    
    # Load j+1 neighbor
    mov %rdx, %rsi
    add %r13, %rsi
    movsd (%r14, %rsi, 8), %xmm4
    
    # Load i-1 neighbor
    mov %rdx, %rsi
    sub %rbx, %rsi
    movsd (%r14, %rsi, 8), %xmm5
    
    # Load i+1 neighbor
    mov %rdx, %rsi
    add %rbx, %rsi
    movsd (%r14, %rsi, 8), %xmm6
    
    # Compute: 0.25*center + 0.125*sum_neighbors
    movsd %xmm0, %xmm7
    mulsd %xmm15, %xmm7  # 0.25*center
    
    # Sum all neighbors
    addsd %xmm1, %xmm2   # (k-1) + (k+1)
    addsd %xmm3, %xmm4   # (j-1) + (j+1)
    addsd %xmm5, %xmm6   # (i-1) + (i+1)
    addsd %xmm2, %xmm4
    addsd %xmm6, %xmm4   # all 6 neighbors summed
    
    mulsd %xmm14, %xmm4  # 0.125*sum
    addsd %xmm4, %xmm7   # final result
    
    # Store in B
    movsd %xmm7, (%r15, %rdx, 8)
    
    inc %rcx
    jmp .loop_k_1
    
.end_k_1:
    inc %r9
    jmp .loop_j_1
    
.end_j_1:
    inc %r8
    jmp .loop_i_1
    
.end_i_1:
    
    # Phase 2: A <- f(B)
    mov $1, %r8  # i = 1
    
.loop_i_2:
    cmp %r11, %r8
    jg .end_i_2
    
    mov %r8, %rax
    imul %r13, %rax
    imul %r13, %rax
    
    mov $1, %r9  # j = 1
    
.loop_j_2:
    cmp %r11, %r9
    jg .end_j_2
    
    mov %rax, %r10
    mov %r9, %rdx
    imul %r13, %rdx
    add %rdx, %r10
    
    mov $1, %rcx  # k = 1
    
.loop_k_2:
    cmp %r11, %rcx
    jg .end_k_2
    
    # Current index
    mov %r10, %rdx
    add %rcx, %rdx
    
    # Load center from B
    movsd (%r15, %rdx, 8), %xmm0
    
    # Load neighbors from B
    movsd -8(%r15, %rdx, 8), %xmm1
    movsd 8(%r15, %rdx, 8), %xmm2
    
    mov %rdx, %rsi
    sub %r13, %rsi
    movsd (%r15, %rsi, 8), %xmm3
    
    mov %rdx, %rsi
    add %r13, %rsi
    movsd (%r15, %rsi, 8), %xmm4
    
    mov %rdx, %rsi
    sub %rbx, %rsi
    movsd (%r15, %rsi, 8), %xmm5
    
    mov %rdx, %rsi
    add %rbx, %rsi
    movsd (%r15, %rsi, 8), %xmm6
    
    # Compute result
    movsd %xmm0, %xmm7
    mulsd %xmm15, %xmm7
    
    addsd %xmm1, %xmm2
    addsd %xmm3, %xmm4
    addsd %xmm5, %xmm6
    addsd %xmm2, %xmm4
    addsd %xmm6, %xmm4
    
    mulsd %xmm14, %xmm4
    addsd %xmm4, %xmm7
    
    # Store in A
    movsd %xmm7, (%r14, %rdx, 8)
    
    inc %rcx
    jmp .loop_k_2
    
.end_k_2:
    inc %r9
    jmp .loop_j_2
    
.end_j_2:
    inc %r8
    jmp .loop_i_2
    
.end_i_2:
    
    # Next timestep
    dec %r12
    jnz .tstep_loop

.exit:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
