.globl heat3d
.type heat3d, @function

heat3d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Check if tsteps <= 0
    testq %rdi, %rdi
    jle .return
    
    # Check if n <= 2
    cmpq $3, %rsi
    jl .return
    
    # Save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    subq $0x20, %rsp
    
    # r12 = tsteps, r13 = n, r14 = A, rcx = B
    movq %rdi, %r12        # tsteps
    movq %rsi, %r13        # n
    movq %rdx, %r14        # A
    # rcx already has B
    
    # Precompute n*n for indexing
    movq %r13, %rax
    imulq %r13, %rax
    movq %rax, %rbx        # rbx = n*n
    
    xorq %r11, %r11        # t = 0
    
.time_loop:
    cmpq %r12, %r11
    jge .time_done
    
    # First phase: compute B from A
    movq $1, %r10          # i = 1
.phase1_i_loop:
    cmpq %r13, %r10
    jge .phase1_i_done
    
    movq $1, %r9           # j = 1
.phase1_j_loop:
    cmpq %r13, %r9
    jge .phase1_j_done
    
    movq $1, %r8           # k = 1
.phase1_k_loop:
    cmpq %r13, %r8
    jge .phase1_k_done
    
    # Calculate index for (i, j, k) in A
    # index = (i*n + j)*n + k
    movq %r10, %rax
    imulq %r13, %rax
    addq %r9, %rax
    imulq %r13, %rax
    addq %r8, %rax
    
    # Load A[i,j,k]
    movsd (%r14, %rax, 8), %xmm0
    
    # Calculate A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
    movq %r10, %rsi
    addq $1, %rsi
    imulq %r13, %rsi
    addq %r9, %rsi
    imulq %r13, %rsi
    addq %r8, %rsi
    movsd (%r14, %rsi, 8), %xmm1
    
    movq %r10, %rsi
    subq $1, %rsi
    imulq %r13, %rsi
    addq %r9, %rsi
    imulq %r13, %rsi
    addq %r8, %rsi
    movsd (%r14, %rsi, 8), %xmm2
    
    subsd %xmm0, %xmm1
    subsd %xmm0, %xmm1
    addsd %xmm2, %xmm1
    mulsd const_0_125(%rip), %xmm1
    
    # Calculate A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
    movq %r10, %rsi
    imulq %r13, %rsi
    movq %r9, %rax
    addq $1, %rax
    addq %rax, %rsi
    imulq %r13, %rsi
    addq %r8, %rsi
    movsd (%r14, %rsi, 8), %xmm3
    
    movq %r10, %rsi
    imulq %r13, %rsi
    movq %r9, %rax
    subq $1, %rax
    addq %rax, %rsi
    imulq %r13, %rsi
    addq %r8, %rsi
    movsd (%r14, %rsi, 8), %xmm4
    
    subsd %xmm0, %xmm3
    subsd %xmm0, %xmm3
    addsd %xmm4, %xmm3
    mulsd const_0_125(%rip), %xmm3
    
    # Calculate A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
    movq %r10, %rsi
    imulq %r13, %rsi
    addq %r9, %rsi
    imulq %r13, %rsi
    movq %r8, %rax
    addq $1, %rax
    addq %rax, %rsi
    movsd (%r14, %rsi, 8), %xmm5
    
    movq %r10, %rsi
    imulq %r13, %rsi
    addq %r9, %rsi
    imulq %r13, %rsi
    movq %r8, %rax
    subq $1, %rax
    addq %rax, %rsi
    movsd (%r14, %rsi, 8), %xmm6
    
    subsd %xmm0, %xmm5
    subsd %xmm0, %xmm5
    addsd %xmm6, %xmm5
    mulsd const_0_125(%rip), %xmm5
    
    # B[i,j,k] = term1 + term2 + term3 + A[i,j,k]
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm0, %xmm1
    
    # Store in B
    movq %r10, %rsi
    imulq %r13, %rsi
    addq %r9, %rsi
    imulq %r13, %rsi
    addq %r8, %rsi
    movsd %xmm1, (%rcx, %rsi, 8)
    
    addq $1, %r8
    jmp .phase1_k_loop
    
.phase1_k_done:
    addq $1, %r9
    jmp .phase1_j_loop
    
.phase1_j_done:
    addq $1, %r10
    jmp .phase1_i_loop
    
.phase1_i_done:
    
    # Second phase: compute A from B (same structure, swapping A and B)
    movq $1, %r10          # i = 1
.phase2_i_loop:
    cmpq %r13, %r10
    jge .phase2_i_done
    
    movq $1, %r9           # j = 1
.phase2_j_loop:
    cmpq %r13, %r9
    jge .phase2_j_done
    
    movq $1, %r8           # k = 1
.phase2_k_loop:
    cmpq %r13, %r8
    jge .phase2_k_done
    
    # Calculate index for (i, j, k) in B
    movq %r10, %rax
    imulq %r13, %rax
    addq %r9, %rax
    imulq %r13, %rax
    addq %r8, %rax
    
    # Load B[i,j,k]
    movsd (%rcx, %rax, 8), %xmm0
    
    # Calculate B[i+1,j,k] - 2*B[i,j,k] + B[i-1,j,k]
    movq %r10, %rsi
    addq $1, %rsi
    imulq %r13, %rsi
    addq %r9, %rsi
    imulq %r13, %rsi
    addq %r8, %rsi
    movsd (%rcx, %rsi, 8), %xmm1
    
    movq %r10, %rsi
    subq $1, %rsi
    imulq %r13, %rsi
    addq %r9, %rsi
    imulq %r13, %rsi
    addq %r8, %rsi
    movsd (%rcx, %rsi, 8), %xmm2
    
    subsd %xmm0, %xmm1
    subsd %xmm0, %xmm1
    addsd %xmm2, %xmm1
    mulsd const_0_125(%rip), %xmm1
    
    # Calculate B[i,j+1,k] - 2*B[i,j,k] + B[i,j-1,k]
    movq %r10, %rsi
    imulq %r13, %rsi
    movq %r9, %rax
    addq $1, %rax
    addq %rax, %rsi
    imulq %r13, %rsi
    addq %r8, %rsi
    movsd (%rcx, %rsi, 8), %xmm3
    
    movq %r10, %rsi
    imulq %r13, %rsi
    movq %r9, %rax
    subq $1, %rax
    addq %rax, %rsi
    imulq %r13, %rsi
    addq %r8, %rsi
    movsd (%rcx, %rsi, 8), %xmm4
    
    subsd %xmm0, %xmm3
    subsd %xmm0, %xmm3
    addsd %xmm4, %xmm3
    mulsd const_0_125(%rip), %xmm3
    
    # Calculate B[i,j,k+1] - 2*B[i,j,k] + B[i,j,k-1]
    movq %r10, %rsi
    imulq %r13, %rsi
    addq %r9, %rsi
    imulq %r13, %rsi
    movq %r8, %rax
    addq $1, %rax
    addq %rax, %rsi
    movsd (%rcx, %rsi, 8), %xmm5
    
    movq %r10, %rsi
    imulq %r13, %rsi
    addq %r9, %rsi
    imulq %r13, %rsi
    movq %r8, %rax
    subq $1, %rax
    addq %rax, %rsi
    movsd (%rcx, %rsi, 8), %xmm6
    
    subsd %xmm0, %xmm5
    subsd %xmm0, %xmm5
    addsd %xmm6, %xmm5
    mulsd const_0_125(%rip), %xmm5
    
    # A[i,j,k] = term1 + term2 + term3 + B[i,j,k]
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm0, %xmm1
    
    # Store in A
    movq %r10, %rsi
    imulq %r13, %rsi
    addq %r9, %rsi
    imulq %r13, %rsi
    addq %r8, %rsi
    movsd %xmm1, (%r14, %rsi, 8)
    
    addq $1, %r8
    jmp .phase2_k_loop
    
.phase2_k_done:
    addq $1, %r9
    jmp .phase2_j_loop
    
.phase2_j_done:
    addq $1, %r10
    jmp .phase2_i_loop
    
.phase2_i_done:
    
    addq $1, %r11
    jmp .time_loop
    
.time_done:
    addq $0x20, %rsp
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    
.return:
    ret

.section .rodata
.align 8
const_0_125:
    .double 0.125
