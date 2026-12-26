    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B

    # Compute constants
    movq %rsi, %r8           # r8 = n
    imulq %r8, %r8           # r8 = n*n (i-stride)
    movq %rsi, %r9           # r9 = n (j-stride)
    
    # r10 = n-2 (last interior index)
    movq %rsi, %r10
    subq $2, %r10            # r10 = n-2

    # r11 = tsteps
    movq %rdi, %r11

    # Constant 0.125
    movsd .Lconst_0125(%rip), %xmm15

.Lstep_loop:
    # Pass 1: compute B from A
    # i from 1 to n-2
    movq $1, %r12            # i = 1
.Li_loop1:
    cmpq %r10, %r12
    jg .Lend_i_loop1
    
    # Compute i*n*n = r12 * r8
    imulq %r8, %r12, %r13    # r13 = i*n*n
    
    # j from 1 to n-2
    movq $1, %r14            # j = 1
.Lj_loop1:
    cmpq %r10, %r14
    jg .Lend_j_loop1
    
    # Compute offset = i*n*n + j*n = r13 + r14*r9
    imulq %r9, %r14, %r15    # r15 = j*n
    addq %r13, %r15          # r15 = offset for (i,j)
    
    # k from 1 to n-2
    movq $1, %rbx            # k = 1
.Lk_loop1:
    cmpq %r10, %rbx
    jg .Lend_k_loop1
    
    # Compute addresses
    # A_ptr = A + r15 + rbx
    leaq (%rdx,%r15), %rbp   # rbp = A + r15
    addq %rbx, %rbp          # rbp = A + r15 + rbx (central A)
    leaq (%rcx,%r15), %rax   # rax = B + r15
    addq %rbx, %rax          # rax = B + r15 + rbx (central B)
    
    # Load central A value
    movsd (%rbp), %xmm0      # xmm0 = A[i,j,k]
    
    # Compute sum = central + all 6 neighbors
    movsd %xmm0, %xmm1       # sum = central
    
    # i+1: A[i+1,j,k]
    movsd (%rbp,%r8), %xmm2
    addsd %xmm2, %xmm1
    
    # i-1
    movq %rbp, %rax
    subq %r8, %rax
    movsd (%rax), %xmm2
    addsd %xmm2, %xmm1
    
    # j+1
    movq %rbp, %rax
    addq %r9, %rax
    movsd (%rax), %xmm2
    addsd %xmm2, %xmm1
    
    # j-1
    movq %rbp, %rax
    subq %r9, %rax
    movsd (%rax), %xmm2
    addsd %xmm2, %xmm1
    
    # k+1
    movq %rbp, %rax
    addq $1, %rax
    movsd (%rax), %xmm2
    addsd %xmm2, %xmm1
    
    # k-1
    movq %rbp, %rax
    subq $1, %rax
    movsd (%rax), %xmm2
    addsd %xmm2, %xmm1
    
    # Now xmm1 = sum of 7 values (central + 6 neighbors)
    # Compute B[i,j,k] = A + 0.125*(sum - 6*A)
    # First compute 6*A in xmm2
    movsd %xmm0, %xmm2
    addsd %xmm0, %xmm2      # 2*A
    addsd %xmm0, %xmm2      # 3*A
    addsd %xmm0, %xmm2      # 4*A
    addsd %xmm0, %xmm2      # 5*A
    addsd %xmm0, %xmm2      # 6*A
    
    subsd %xmm2, %xmm1      # xmm1 = sum - 6*A = D_i+D_j+D_k
    mulsd %xmm15, %xmm1     # xmm1 = 0.125*(D_i+D_j+D_k)
    addsd %xmm0, %xmm1      # xmm1 = A + 0.125*(D_i+D_j+D_k)
    
    # Store to B (central B address in rax was clobbered, recompute)
    leaq (%rcx,%r15), %rax
    addq %rbx, %rax
    movsd %xmm1, (%rax)
    
    incq %rbx
    jmp .Lk_loop1
.Lend_k_loop1:
    incq %r14
    jmp .Lj_loop1
.Lend_j_loop1:
    incq %r12
    jmp .Li_loop1
.Lend_i_loop1:

    # Pass 2: compute A from B
    movq $1, %r12            # i = 1
.Li_loop2:
    cmpq %r10, %r12
    jg .Lend_i_loop2
    
    imulq %r8, %r12, %r13    # r13 = i*n*n
    
    movq $1, %r14            # j = 1
.Lj_loop2:
    cmpq %r10, %r14
    jg .Lend_j_loop2
    
    imulq %r9, %r14, %r15    # r15 = j*n
    addq %r13, %r15          # r15 = offset for (i,j)
    
    movq $1, %rbx            # k = 1
.Lk_loop2:
    cmpq %r10, %rbx
    jg .Lend_k_loop2
    
    # B_ptr = B + r15 + rbx
    leaq (%rcx,%r15), %rbp   # rbp = B + r15
    addq %rbx, %rbp          # rbp = B + r15 + rbx (central B)
    leaq (%rdx,%r15), %rax   # rax = A + r15
    addq %rbx, %rax          # rax = A + r15 + rbx (central A)
    
    # Load central B value
    movsd (%rbp), %xmm0      # xmm0 = B[i,j,k]
    
    # Compute sum = central + all 6 neighbors
    movsd %xmm0, %xmm1       # sum = central
    
    # i+1
    movsd (%rbp,%r8), %xmm2
    addsd %xmm2, %xmm1
    
    # i-1
    movq %rbp, %rax
    subq %r8, %rax
    movsd (%rax), %xmm2
    addsd %xmm2, %xmm1
    
    # j+1
    movq %rbp, %rax
    addq %r9, %rax
    movsd (%rax), %xmm2
    addsd %xmm2, %xmm1
    
    # j-1
    movq %rbp, %rax
    subq %r9, %rax
    movsd (%rax), %xmm2
    addsd %xmm2, %xmm1
    
    # k+1
    movq %rbp, %rax
    addq $1, %rax
    movsd (%rax), %xmm2
    addsd %xmm2, %xmm1
    
    # k-1
    movq %rbp, %rax
    subq $1, %rax
    movsd (%rax), %xmm2
    addsd %xmm2, %xmm1
    
    # Compute 6*B in xmm2
    movsd %xmm0, %xmm2
    addsd %xmm0, %xmm2
    addsd %xmm0, %xmm2
    addsd %xmm0, %xmm2
    addsd %xmm0, %xmm2
    addsd %xmm0, %xmm2
    
    subsd %xmm2, %xmm1      # xmm1 = sum - 6*B = D_i+D_j+D_k
    mulsd %xmm15, %xmm1     # xmm1 = 0.125*(D_i+D_j+D_k)
    addsd %xmm0, %xmm1      # xmm1 = B + 0.125*(D_i+D_j+D_k)
    
    # Store to A (rax was clobbered, recompute)
    leaq (%rdx,%r15), %rax
    addq %rbx, %rax
    movsd %xmm1, (%rax)
    
    incq %rbx
    jmp .Lk_loop2
.Lend_k_loop2:
    incq %r14
    jmp .Lj_loop2
.Lend_j_loop2:
    incq %r12
    jmp .Li_loop2
.Lend_i_loop2:

    # Decrement tsteps
    decq %r11
    jnz .Lstep_loop

    # Restore registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .section .rodata
.Lconst_0125:
    .double 0.125

    .size heat3d, .-heat3d
