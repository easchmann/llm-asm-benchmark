.globl heat3d
heat3d:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Store arguments in callee-saved registers
    mov %rdi, %r15   # r15 = tsteps
    mov %rsi, %r12   # r12 = n
    mov %rdx, %r13   # r13 = A
    mov %rcx, %r14   # r14 = B
    
    # Precompute n*n for i-direction stride
    mov %r12, %r11
    imul %r12, %r11  # r11 = n*n
    
    # r10 = timestep counter
    xor %r10, %r10
    
.tstep_loop:
    cmp %r15, %r10
    jge .done
    
    # Phase 1: Compute B from A
    mov $1, %r8      # i = 1
.phase1_i_loop:
    mov %r12, %rax
    sub $2, %rax     # rax = n - 2
    cmp %rax, %r8
    jg .phase1_i_done
    
    mov $1, %r9      # j = 1
.phase1_j_loop:
    cmp %rax, %r9
    jg .phase1_j_done
    
    mov $1, %rbx     # k = 1
.phase1_k_loop:
    cmp %rax, %rbx
    jg .phase1_k_done
    
    # Compute linear index: idx = (i*n + j)*n + k
    mov %r8, %rcx
    imul %r12, %rcx
    add %r9, %rcx
    imul %r12, %rcx
    add %rbx, %rcx
    
    # Load center element
    movsd (%r13,%rcx,8), %xmm0
    
    # i-direction: (A[i-1,j,k] - 2*A[i,j,k] + A[i+1,j,k]) * 0.125
    mov %rcx, %rdx
    sub %r11, %rdx
    movsd (%r13,%rdx,8), %xmm1  # A[i-1,j,k]
    
    mov %rcx, %rdx
    add %r11, %rdx
    movsd (%r13,%rdx,8), %xmm2  # A[i+1,j,k]
    
    addsd %xmm2, %xmm1
    movsd .LC1(%rip), %xmm2
    mulsd %xmm0, %xmm2
    subsd %xmm2, %xmm1
    movsd .LC2(%rip), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, %xmm5
    
    # j-direction: (A[i,j-1,k] - 2*A[i,j,k] + A[i,j+1,k]) * 0.125
    mov %rcx, %rdx
    sub %r12, %rdx
    movsd (%r13,%rdx,8), %xmm1  # A[i,j-1,k]
    
    mov %rcx, %rdx
    add %r12, %rdx
    movsd (%r13,%rdx,8), %xmm2  # A[i,j+1,k]
    
    addsd %xmm2, %xmm1
    movsd .LC1(%rip), %xmm2
    mulsd %xmm0, %xmm2
    subsd %xmm2, %xmm1
    movsd .LC2(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm5
    
    # k-direction: (A[i,j,k-1] - 2*A[i,j,k] + A[i,j,k+1]) * 0.125
    mov %rcx, %rdx
    sub $1, %rdx
    movsd (%r13,%rdx,8), %xmm1  # A[i,j,k-1]
    
    mov %rcx, %rdx
    add $1, %rdx
    movsd (%r13,%rdx,8), %xmm2  # A[i,j,k+1]
    
    addsd %xmm2, %xmm1
    movsd .LC1(%rip), %xmm2
    mulsd %xmm0, %xmm2
    subsd %xmm2, %xmm1
    movsd .LC2(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm5
    
    # Add center and store in B
    addsd %xmm0, %xmm5
    movsd %xmm5, (%r14,%rcx,8)
    
    inc %rbx
    jmp .phase1_k_loop
.phase1_k_done:
    inc %r9
    jmp .phase1_j_loop
.phase1_j_done:
    inc %r8
    jmp .phase1_i_loop
.phase1_i_done:
    
    # Phase 2: Compute A from B
    mov $1, %r8
.phase2_i_loop:
    mov %r12, %rax
    sub $2, %rax
    cmp %rax, %r8
    jg .phase2_i_done
    
    mov $1, %r9
.phase2_j_loop:
    cmp %rax, %r9
    jg .phase2_j_done
    
    mov $1, %rbx
.phase2_k_loop:
    cmp %rax, %rbx
    jg .phase2_k_done
    
    mov %r8, %rcx
    imul %r12, %rcx
    add %r9, %rcx
    imul %r12, %rcx
    add %rbx, %rcx
    
    movsd (%r14,%rcx,8), %xmm0
    
    mov %rcx, %rdx
    sub %r11, %rdx
    movsd (%r14,%rdx,8), %xmm1
    
    mov %rcx, %rdx
    add %r11, %rdx
    movsd (%r14,%rdx,8), %xmm2
    
    addsd %xmm2, %xmm1
    movsd .LC1(%rip), %xmm2
    mulsd %xmm0, %xmm2
    subsd %xmm2, %xmm1
    movsd .LC2(%rip), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, %xmm5
    
    mov %rcx, %rdx
    sub %r12, %rdx
    movsd (%r14,%rdx,8), %xmm1
    
    mov %rcx, %rdx
    add %r12, %rdx
    movsd (%r14,%rdx,8), %xmm2
    
    addsd %xmm2, %xmm1
    movsd .LC1(%rip), %xmm2
    mulsd %xmm0, %xmm2
    subsd %xmm2, %xmm1
    movsd .LC2(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm5
    
    mov %rcx, %rdx
    sub $1, %rdx
    movsd (%r14,%rdx,8), %xmm1
    
    mov %rcx, %rdx
    add $1, %rdx
    movsd (%r14,%rdx,8), %xmm2
    
    addsd %xmm2, %xmm1
    movsd .LC1(%rip), %xmm2
    mulsd %xmm0, %xmm2
    subsd %xmm2, %xmm1
    movsd .LC2(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm5
    
    addsd %xmm0, %xmm5
    movsd %xmm5, (%r13,%rcx,8)
    
    inc %rbx
    jmp .phase2_k_loop
.phase2_k_done:
    inc %r9
    jmp .phase2_j_loop
.phase2_j_done:
    inc %r8
    jmp .phase2_i_loop
.phase2_i_done:
    
    inc %r10
    jmp .tstep_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.align 8
.LC1:
    .double 2.0
.LC2:
    .double 0.125
