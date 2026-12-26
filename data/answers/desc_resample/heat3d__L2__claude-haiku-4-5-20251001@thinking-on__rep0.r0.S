.globl heat3d
heat3d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rsi, %r8      # r8 = n
    movq %rsi, %r9      # r9 = n
    imulq %r8, %r9      # r9 = n*n
    
    movq %rdi, %r10     # r10 = tsteps
    testq %r10, %r10
    jz .Lreturn
    
.Ltime_step:
    # First phase: B = A + 0.125 * stencil(A)
    movq $1, %r11       # i = 1
    leaq -1(%r8), %r12  # r12 = n - 1
.Li_loop1:
    cmpq %r12, %r11
    jge .Li_loop1_end
    
    movq %r11, %rax
    imulq %r9, %rax     # rax = i * n^2
    
    movq $1, %r13       # j = 1
.Lj_loop1:
    cmpq %r12, %r13
    jge .Lj_loop1_end
    
    movq %r13, %rbx
    imulq %r8, %rbx     # rbx = j * n
    addq %rax, %rbx     # rbx = i*n^2 + j*n
    
    movq $1, %r14       # k = 1
.Lk_loop1:
    cmpq %r12, %r14
    jge .Lk_loop1_end
    
    leaq (%rbx,%r14), %r15  # r15 = i*n^2 + j*n + k
    
    # Load A[i,j,k]
    movsd (%rdx,%r15,8), %xmm0
    
    # Load 6 neighbors
    leaq (%r15,%r9), %rax
    movsd (%rdx,%rax,8), %xmm1  # A[i+1,j,k]
    
    movq %r15, %rax
    subq %r9, %rax
    movsd (%rdx,%rax,8), %xmm2  # A[i-1,j,k]
    
    leaq (%r15,%r8), %rax
    movsd (%rdx,%rax,8), %xmm3  # A[i,j+1,k]
    
    movq %r15, %rax
    subq %r8, %rax
    movsd (%rdx,%rax,8), %xmm4  # A[i,j-1,k]
    
    movsd 8(%rdx,%r15,8), %xmm5     # A[i,j,k+1]
    movsd -8(%rdx,%r15,8), %xmm6    # A[i,j,k-1]
    
    # Sum all 6 neighbors
    addsd %xmm2, %xmm1
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    
    # Compute 6 * A[i,j,k]
    movsd %xmm0, %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, %xmm3
    addsd %xmm3, %xmm3
    addsd %xmm2, %xmm3
    
    # stencil = neighbors - 6*A[i,j,k]
    subsd %xmm3, %xmm1
    
    # multiply by 1/8
    movsd one_eighth(%rip), %xmm2
    mulsd %xmm2, %xmm1
    
    # B[i,j,k] = A[i,j,k] + 0.125*stencil
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rcx,%r15,8)
    
    incq %r14
    jmp .Lk_loop1
    
.Lk_loop1_end:
    incq %r13
    jmp .Lj_loop1
    
.Lj_loop1_end:
    incq %r11
    jmp .Li_loop1
    
.Li_loop1_end:
    
    # Second phase: A = B + 0.125 * stencil(B)
    movq $1, %r11
.Li_loop2:
    cmpq %r12, %r11
    jge .Li_loop2_end
    
    movq %r11, %rax
    imulq %r9, %rax
    
    movq $1, %r13
.Lj_loop2:
    cmpq %r12, %r13
    jge .Lj_loop2_end
    
    movq %r13, %rbx
    imulq %r8, %rbx
    addq %rax, %rbx
    
    movq $1, %r14
.Lk_loop2:
    cmpq %r12, %r14
    jge .Lk_loop2_end
    
    leaq (%rbx,%r14), %r15
    
    # Load B[i,j,k]
    movsd (%rcx,%r15,8), %xmm0
    
    # Load 6 neighbors from B
    leaq (%r15,%r9), %rax
    movsd (%rcx,%rax,8), %xmm1
    
    movq %r15, %rax
    subq %r9, %rax
    movsd (%rcx,%rax,8), %xmm2
    
    leaq (%r15,%r8), %rax
    movsd (%rcx,%rax,8), %xmm3
    
    movq %r15, %rax
    subq %r8, %rax
    movsd (%rcx,%rax,8), %xmm4
    
    movsd 8(%rcx,%r15,8), %xmm5
    movsd -8(%rcx,%r15,8), %xmm6
    
    addsd %xmm2, %xmm1
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    
    movsd %xmm0, %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, %xmm3
    addsd %xmm3, %xmm3
    addsd %xmm2, %xmm3
    
    subsd %xmm3, %xmm1
    
    movsd one_eighth(%rip), %xmm2
    mulsd %xmm2, %xmm1
    
    # A[i,j,k] = B[i,j,k] + 0.125*stencil
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdx,%r15,8)
    
    incq %r14
    jmp .Lk_loop2
    
.Lk_loop2_end:
    incq %r13
    jmp .Lj_loop2
    
.Lj_loop2_end:
    incq %r11
    jmp .Li_loop2
    
.Li_loop2_end:
    
    decq %r10
    jnz .Ltime_step
    
.Lreturn:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret

.section .rodata
one_eighth: .double 0.125
