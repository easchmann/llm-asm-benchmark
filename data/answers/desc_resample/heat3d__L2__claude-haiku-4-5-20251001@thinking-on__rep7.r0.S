.globl heat3d
heat3d:
    pushq %rbp
    movq %rsp, %rbp
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r8          # r8 = tsteps
    movq %rsi, %r9          # r9 = n
    movq %rdx, %r10         # r10 = A
    movq %rcx, %r11         # r11 = B
    
    testq %r8, %r8
    jz .heat_done
    
    cmpq $3, %r9
    jl .heat_done
    
    leaq -1(%r9), %r12      # r12 = n - 1 (loop limit)
    
    xorq %r13, %r13         # r13 = timestep counter
.heat_timestep:
    cmpq %r8, %r13
    jge .heat_done
    
    # Pass 1: Compute B from A
    movq $1, %r14           # r14 = i
.heat_i_loop_1:
    cmpq %r12, %r14
    jge .heat_i_loop_1_end
    
    movq $1, %r15           # r15 = j
.heat_j_loop_1:
    cmpq %r12, %r15
    jge .heat_j_loop_1_end
    
    # Precompute (i*n + j)*n
    movq %r14, %rax
    imulq %r9, %rax
    addq %r15, %rax
    imulq %r9, %rax         # rax = (i*n + j)*n
    
    movq $1, %rbx           # rbx = k
.heat_k_loop_1:
    cmpq %r12, %rbx
    jge .heat_k_loop_1_end
    
    movq %rax, %rcx
    addq %rbx, %rcx         # rcx = (i*n + j)*n + k
    
    # Load A[i,j,k]
    movsd 0(%r10, %rcx, 8), %xmm0
    
    # Compute D_i A = A[i-1,j,k] - 2*A[i,j,k] + A[i+1,j,k]
    movq %r14, %rdx
    subq $1, %rdx
    imulq %r9, %rdx
    addq %r15, %rdx
    imulq %r9, %rdx
    addq %rbx, %rdx
    movsd 0(%r10, %rdx, 8), %xmm1  # A[i-1,j,k]
    
    movq %r14, %rdx
    addq $1, %rdx
    imulq %r9, %rdx
    addq %r15, %rdx
    imulq %r9, %rdx
    addq %rbx, %rdx
    movsd 0(%r10, %rdx, 8), %xmm2  # A[i+1,j,k]
    
    addsd %xmm2, %xmm1
    movsd .const_2(%rip), %xmm2
    movsd %xmm0, %xmm3
    mulsd %xmm2, %xmm3
    subsd %xmm3, %xmm1  # xmm1 = D_i A
    
    # Compute D_j A = A[i,j-1,k] - 2*A[i,j,k] + A[i,j+1,k]
    movq %r14, %rdx
    imulq %r9, %rdx
    movq %r15, %rsi
    subq $1, %rsi
    addq %rsi, %rdx
    imulq %r9, %rdx
    addq %rbx, %rdx
    movsd 0(%r10, %rdx, 8), %xmm2  # A[i,j-1,k]
    
    movq %r14, %rdx
    imulq %r9, %rdx
    movq %r15, %rsi
    addq $1, %rsi
    addq %rsi, %rdx
    imulq %r9, %rdx
    addq %rbx, %rdx
    movsd 0(%r10, %rdx, 8), %xmm3  # A[i,j+1,k]
    
    addsd %xmm3, %xmm2
    movsd %xmm0, %xmm3
    movsd .const_2(%rip), %xmm4
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2  # xmm2 = D_j A
    
    # Compute D_k A = A[i,j,k-1] - 2*A[i,j,k] + A[i,j,k+1]
    movq %r14, %rdx
    imulq %r9, %rdx
    addq %r15, %rdx
    imulq %r9, %rdx
    movq %rbx, %rsi
    subq $1, %rsi
    addq %rsi, %rdx
    movsd 0(%r10, %rdx, 8), %xmm3  # A[i,j,k-1]
    
    movq %r14, %rdx
    imulq %r9, %rdx
    addq %r15, %rdx
    imulq %r9, %rdx
    movq %rbx, %rsi
    addq $1, %rsi
    addq %rsi, %rdx
    movsd 0(%r10, %rdx, 8), %xmm4  # A[i,j,k+1]
    
    addsd %xmm4, %xmm3
    movsd %xmm0, %xmm4
    movsd .const_2(%rip), %xmm5
    mulsd %xmm5, %xmm4
    subsd %xmm4, %xmm3  # xmm3 = D_k A
    
    # Compute B[i,j,k] = A[i,j,k] + 0.125 * (D_i + D_j + D_k)
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    mulsd .const_one_eighth(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 0(%r11, %rcx, 8)
    
    incq %rbx
    jmp .heat_k_loop_1
.heat_k_loop_1_end:
    incq %r15
    jmp .heat_j_loop_1
.heat_j_loop_1_end:
    incq %r14
    jmp .heat_i_loop_1
.heat_i_loop_1_end:
    
    # Pass 2: Compute A from B (same stencil applied to B)
    movq $1, %r14           # r14 = i
.heat_i_loop_2:
    cmpq %r12, %r14
    jge .heat_i_loop_2_end
    
    movq $1, %r15           # r15 = j
.heat_j_loop_2:
    cmpq %r12, %r15
    jge .heat_j_loop_2_end
    
    movq %r14, %rax
    imulq %r9, %rax
    addq %r15, %rax
    imulq %r9, %rax
    
    movq $1, %rbx           # rbx = k
.heat_k_loop_2:
    cmpq %r12, %rbx
    jge .heat_k_loop_2_end
    
    movq %rax, %rcx
    addq %rbx, %rcx
    
    movsd 0(%r11, %rcx, 8), %xmm0
    
    # Compute D_i B
    movq %r14, %rdx
    subq $1, %rdx
    imulq %r9, %rdx
    addq %r15, %rdx
    imulq %r9, %rdx
    addq %rbx, %rdx
    movsd 0(%r11, %rdx, 8), %xmm1
    
    movq %r14, %rdx
    addq $1, %rdx
    imulq %r9, %rdx
    addq %r15, %rdx
    imulq %r9, %rdx
    addq %rbx, %rdx
    movsd 0(%r11, %rdx, 8), %xmm2
    
    addsd %xmm2, %xmm1
    movsd .const_2(%rip), %xmm2
    movsd %xmm0, %xmm3
    mulsd %xmm2, %xmm3
    subsd %xmm3, %xmm1
    
    # Compute D_j B
    movq %r14, %rdx
    imulq %r9, %rdx
    movq %r15, %rsi
    subq $1, %rsi
    addq %rsi, %rdx
    imulq %r9, %rdx
    addq %rbx, %rdx
    movsd 0(%r11, %rdx, 8), %xmm2
    
    movq %r14, %rdx
    imulq %r9, %rdx
    movq %r15, %rsi
    addq $1, %rsi
    addq %rsi, %rdx
    imulq %r9, %rdx
    addq %rbx, %rdx
    movsd 0(%r11, %rdx, 8), %xmm3
    
    addsd %xmm3, %xmm2
    movsd %xmm0, %xmm3
    movsd .const_2(%rip), %xmm4
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    
    # Compute D_k B
    movq %r14, %rdx
    imulq %r9, %rdx
    addq %r15, %rdx
    imulq %r9, %rdx
    movq %rbx, %rsi
    subq $1, %rsi
    addq %rsi, %rdx
    movsd 0(%r11, %rdx, 8), %xmm3
    
    movq %r14, %rdx
    imulq %r9, %rdx
    addq %r15, %rdx
    imulq %r9, %rdx
    movq %rbx, %rsi
    addq $1, %rsi
    addq %rsi, %rdx
    movsd 0(%r11, %rdx, 8), %xmm4
    
    addsd %xmm4, %xmm3
    movsd %xmm0, %xmm4
    movsd .const_2(%rip), %xmm5
    mulsd %xmm5, %xmm4
    subsd %xmm4, %xmm3
    
    # Compute A[i,j,k] = B[i,j,k] + 0.125 * (D_i + D_j + D_k)
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    mulsd .const_one_eighth(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 0(%r10, %rcx, 8)
    
    incq %rbx
    jmp .heat_k_loop_2
.heat_k_loop_2_end:
    incq %r15
    jmp .heat_j_loop_2
.heat_j_loop_2_end:
    incq %r14
    jmp .heat_i_loop_2
.heat_i_loop_2_end:
    
    incq %r13
    jmp .heat_timestep
    
.heat_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .data
.align 8
.const_2:
    .double 2.0
.const_one_eighth:
    .double 0.125
