    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Load constant
    movsd .L125(%rip), %xmm15      # 0.125
    
    # Compute n-2 for loop bounds
    movq %rsi, %r10
    subq $2, %r10            # r10 = n-2 (loop count for i, j, k)
    
    # Precompute strides in bytes
    movq %rsi, %rax
    imulq %rsi, %rax         # rax = n*n
    shlq $3, %rax            # rax = n*n*8 (plane stride in bytes)
    movq %rax, %r12          # r12 = plane_stride_bytes
    
    movq %rsi, %rbx
    shlq $3, %rbx            # rbx = n*8 (row stride in bytes)
    
    # Time step loop counter
    movq %rdi, %r9           # r9 = tsteps remaining
    
.Ltloop:
    testq %r9, %r9
    jz .Ldone
    
    # ========== FIRST SWEEP: B from A ==========
    # Loop i = 1 to n-2
    movq $1, %r13            # i
.Li1:
    cmpq %r10, %r13
    jg .Lend_i1
    
    # Loop j = 1 to n-2
    movq $1, %r14            # j
.Lj1:
    cmpq %r10, %r14
    jg .Lend_j1
    
    # Compute base offset: (i*n + j)*n + 1, in elements
    movq %r13, %rax
    imulq %rsi, %rax         # i*n
    addq %r14, %rax          # i*n + j
    imulq %rsi, %rax         # (i*n+j)*n
    addq $1, %rax            # + 1

    # Convert to byte offset and get pointers
    shlq $3, %rax            # byte offset
    leaq (%rdx,%rax), %r15   # &A[i][j][1]
    leaq (%rcx,%rax), %r16   # &B[i][j][1]
    
    # Set up pointers for the 7-point stencil in A
    leaq (%r15,%rbx), %r8    # A[i+1][j][1]
    subq %rbx, %r8           # back to A[i][j][1]
    movq %r15, %r11
    subq %rbx, %r11          # A[i-1][j][1]
    
    leaq (%r15,%rbx), %rax   # A[i][j+1][1] (add row stride)
    subq %rbx, %r15          # A[i][j-1][1]
    movq %r15, %rdi          # save A[i][j-1][1]
    movq %rax, %rsi          # save A[i][j+1][1]
    leaq (%rdi,%rbx), %r15   # restore A[i][j][1]
    
    # Loop k = 1 to n-2
    movq $1, %rbx            # k
.Lk1:
    cmpq %r10, %rbx
    jg .Lend_k1
    
    # Load stencil values from A
    movsd (%r15), %xmm0        # A[i][j][k]
    movsd -8(%r15), %xmm1      # A[i][j][k-1]
    movsd 8(%r15), %xmm2       # A[i][j][k+1]
    movsd (%r11), %xmm3        # A[i-1][j][k]
    movsd (%r8), %xmm4         # A[i+1][j][k]
    movsd (%rdi), %xmm5        # A[i][j-1][k]
    movsd (%rsi), %xmm6        # A[i][j+1][k]
    
    # Compute tmp1 = A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k]
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7         # 2*A[i][j][k]
    movsd %xmm6, %xmm8
    subsd %xmm7, %xmm8         # A[i][j+1] - 2*A[i][j]
    addsd %xmm5, %xmm8         # + A[i][j-1]

    # Compute tmp2 = A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1]
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7         # 2*A[i][j][k]
    movsd %xmm2, %xmm9
    subsd %xmm7, %xmm9         # A[i][j][k+1] - 2*A[i][j][k]
    addsd %xmm1, %xmm9         # + A[i][j][k-1]

    # Compute tmp3 = A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k]
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7         # 2*A[i][j][k]
    movsd %xmm4, %xmm10
    subsd %xmm7, %xmm10        # A[i+1] - 2*A[i]
    addsd %xmm3, %xmm10        # + A[i-1]

    # Sum all three and apply coefficient
    addsd %xmm8, %xmm9
    addsd %xmm10, %xmm9
    mulsd %xmm15, %xmm9        # 0.125 * sum
    
    # B[i][j][k] = A[i][j][k] + 0.125 * sum
    addsd %xmm0, %xmm9
    movsd %xmm9, (%r16)
    
    # Advance all pointers by 8 bytes (one double)
    addq $8, %r15
    addq $8, %r16
    addq $8, %r11
    addq $8, %r8
    addq $8, %rdi
    addq $8, %rsi
    
    incq %rbx
    jmp .Lk1
    
.Lend_k1:
    # Restore row stride for next j
    movq %rsi, %rbx
    incq %r14
    jmp .Lj1
    
.Lend_j1:
    incq %r13
    jmp .Li1
    
.Lend_i1:
    
    # ========== SECOND SWEEP: A from B ==========
    movq $1, %r13            # i
.Li2:
    cmpq %r10, %r13
    jg .Lend_i2
    
    movq $1, %r14            # j
.Lj2:
    cmpq %r10, %r14
    jg .Lend_j2
    
    # Compute base offset: (i*n + j)*n + 1, in elements
    movq %r13, %rax
    imulq %rsi, %rax         # i*n
    addq %r14, %rax          # i*n + j
    imulq %rsi, %rax         # (i*n+j)*n
    addq $1, %rax            # + 1
    
    # Convert to byte offset and get pointers
    shlq $3, %rax
    leaq (%rcx,%rax), %r15   # &B[i][j][1]
    leaq (%rdx,%rax), %r16   # &A[i][j][1]
    
    # Set up pointers for stencil in B
    movq %r15, %r11
    subq %rbx, %r11          # B[i-1][j][1]
    leaq (%r15,%rbx), %r8    # B[i+1][j][1]
    
    leaq (%r15,%rbx), %rax   # B[i][j+1][1]
    subq %rbx, %r15          # B[i][j-1][1]
    movq %r15, %rdi          # save B[i][j-1][1]
    movq %rax, %rsi          # save B[i][j+1][1]
    leaq (%rdi,%rbx), %r15   # restore B[i][j][1]
    
    # Loop k = 1 to n-2
    movq $1, %rbx            # k
.Lk2:
    cmpq %r10, %rbx
    jg .Lend_k2
    
    # Load stencil values from B
    movsd (%r15), %xmm0        # B[i][j][k]
    movsd -8(%r15), %xmm1      # B[i][j][k-1]
    movsd 8(%r15), %xmm2       # B[i][j][k+1]
    movsd (%r11), %xmm3        # B[i-1][j][k]
    movsd (%r8), %xmm4         # B[i+1][j][k]
    movsd (%rdi), %xmm5        # B[i][j-1][k]
    movsd (%rsi), %xmm6        # B[i][j+1][k]
    
    # Compute tmp1 = B[i][j+1][k] - 2*B[i][j][k] + B[i][j-1][k]
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7         # 2*B[i][j][k]
    movsd %xmm6, %xmm8
    subsd %xmm7, %xmm8         # B[i][j+1] - 2*B[i][j]
    addsd %xmm5, %xmm8         # + B[i][j-1]

    # Compute tmp2 = B[i][j][k+1] - 2*B[i][j][k] + B[i][j][k-1]
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    movsd %xmm2, %xmm9
    subsd %xmm7, %xmm9
    addsd %xmm1, %xmm9

    # Compute tmp3 = B[i+1][j][k] - 2*B[i][j][k] + B[i-1][j][k]
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    movsd %xmm4, %xmm10
    subsd %xmm7, %xmm10
    addsd %xmm3, %xmm10

    # Sum and compute A[i][j][k]
    addsd %xmm8, %xmm9
    addsd %xmm10, %xmm9
    mulsd %xmm15, %xmm9        # 0.125 * sum
    addsd %xmm0, %xmm9
    movsd %xmm9, (%r16)
    
    # Advance all pointers
    addq $8, %r15
    addq $8, %r16
    addq $8, %r11
    addq $8, %r8
    addq $8, %rdi
    addq $8, %rsi
    
    incq %rbx
    jmp .Lk2
    
.Lend_k2:
    # Restore row stride for next j
    movq %rsi, %rbx
    incq %r14
    jmp .Lj2
    
.Lend_j2:
    incq %r13
    jmp .Li2
    
.Lend_i2:
    
    decq %r9
    jmp .Ltloop
    
.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
.L125:  .double 0.125

    .text
    .size heat3d, .-heat3d
