.globl heat3d
heat3d:
    pushq %rbp
    movq %rsp, %rbp
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12        # r12 = tsteps
    movq %rsi, %r13        # r13 = n
    movq %rdx, %r14        # r14 = A
    movq %rcx, %r15        # r15 = B
    
    # Precompute n*n
    movq %r13, %rbx
    imulq %r13, %rbx
    
    # Precompute n-1 for loop limit
    leaq -1(%r13), %rcx
    
    xorl %r8d, %r8d        # timestep counter
    
.loop_timestep:
    cmpl %r12d, %r8d
    jge .exit
    
    # ==== PASS 1: A -> B ====
    movq $1, %r9           # i = 1
    
.p1_loop_i:
    cmpq %rcx, %r9
    jge .p2_start
    
    movq $1, %r10          # j = 1
    
.p1_loop_j:
    cmpq %rcx, %r10
    jge .p1_next_i
    
    movq $1, %r11          # k = 1
    
.p1_loop_k:
    cmpq %rcx, %r11
    jge .p1_next_j
    
    # Compute index = (i*n + j)*n + k
    movq %r9, %rax
    imulq %r13, %rax
    addq %r10, %rax
    imulq %r13, %rax
    addq %r11, %rax
    
    # Load center
    movsd (%r14, %rax, 8), %xmm0
    
    # Load and accumulate neighbors from A
    # i-1 and i+1
    movq %rax, %r8
    subq %rbx, %r8
    movsd (%r14, %r8, 8), %xmm1
    
    movq %rax, %r8
    addq %rbx, %r8
    addsd (%r14, %r8, 8), %xmm1
    
    # j-1 and j+1
    movq %rax, %r8
    subq %r13, %r8
    movsd (%r14, %r8, 8), %xmm2
    addsd %xmm2, %xmm1
    
    movq %rax, %r8
    addq %r13, %r8
    addsd (%r14, %r8, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # k-1 and k+1
    movsd -8(%r14, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    addsd 8(%r14, %rax, 8), %xmm1
    
    # Apply stencil: result = center + 0.125 * (sum_neighbors - 6*center)
    movsd %xmm0, %xmm3
    mulsd .c_6(%rip), %xmm3
    subsd %xmm3, %xmm1
    mulsd .c_0125(%rip), %xmm1
    addsd %xmm1, %xmm0
    
    movsd %xmm0, (%r15, %rax, 8)
    
    incq %r11
    jmp .p1_loop_k
    
.p1_next_j:
    incq %r10
    jmp .p1_loop_j
    
.p1_next_i:
    incq %r9
    jmp .p1_loop_i
    
    # ==== PASS 2: B -> A ====
.p2_start:
    movq $1, %r9
    
.p2_loop_i:
    cmpq %rcx, %r9
    jge .p2_end
    
    movq $1, %r10
    
.p2_loop_j:
    cmpq %rcx, %r10
    jge .p2_next_i
    
    movq $1, %r11
    
.p2_loop_k:
    cmpq %rcx, %r11
    jge .p2_next_j
    
    # Compute index
    movq %r9, %rax
    imulq %r13, %rax
    addq %r10, %rax
    imulq %r13, %rax
    addq %r11, %rax
    
    # Load center from B
    movsd (%r15, %rax, 8), %xmm0
    
    # Load and accumulate neighbors from B
    movq %rax, %r8
    subq %rbx, %r8
    movsd (%r15, %r8, 8), %xmm1
    
    movq %rax, %r8
    addq %rbx, %r8
    addsd (%r15, %r8, 8), %xmm1
    
    movq %rax, %r8
    subq %r13, %r8
    movsd (%r15, %r8, 8), %xmm2
    addsd %xmm2, %xmm1
    
    movq %rax, %r8
    addq %r13, %r8
    addsd (%r15, %r8, 8), %xmm2
    addsd %xmm2, %xmm1
    
    movsd -8(%r15, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    addsd 8(%r15, %rax, 8), %xmm1
    
    # Apply stencil
    movsd %xmm0, %xmm3
    mulsd .c_6(%rip), %xmm3
    subsd %xmm3, %xmm1
    mulsd .c_0125(%rip), %xmm1
    addsd %xmm1, %xmm0
    
    movsd %xmm0, (%r14, %rax, 8)
    
    incq %r11
    jmp .p2_loop_k
    
.p2_next_j:
    incq %r10
    jmp .p2_loop_j
    
.p2_next_i:
    incq %r9
    jmp .p2_loop_i
    
.p2_end:
    incl %r8d
    jmp .loop_timestep
    
.exit:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.c_0125:
    .double 0.125
.align 8
.c_6:
    .double 6.0
