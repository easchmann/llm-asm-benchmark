    .text
    .globl heat3d
    .type heat3d, @function

# heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq %rdi, %r15          # tsteps
    movq %rsi, %r14          # n
    movq %rdx, %r13          # A
    movq %rcx, %r12          # B

    # compute n2 = n*n
    movq %r14, %rax
    imulq %rax, %rax
    movq %rax, %r10          # r10 = n*n

    # loop tsteps
.Lt_loop:
    # copy A->B with interior update (inlined)
    # save current A/B pointers
    pushq %r13
    pushq %r12
    
    # setup for update: A in r13, B in r12, n in r14, n2 in r10
    movq %r13, %r8           # save A pointer
    movq %r12, %r9           # save B pointer
    
    # loop i from 1 to n-2
    movq $1, %rbp            # i
.Li_loop:
    cmpq %r14, %rbp
    jge .Ldone_i

    # loop j from 1 to n-2
    movq $1, %rbx            # j
.Lj_loop:
    cmpq %r14, %rbx
    jge .Ldone_j

    # Compute base offset for this (i,j) row: (i*n + j)*n = i*n*n + j*n
    movq %rbp, %rax
    imulq %r10, %rax         # i*n*n
    movq %rbx, %rdx
    imulq %r14, %rdx         # j*n
    addq %rax, %rdx          # rdx = i*n*n + j*n

    # k loop: k=1 to n-2
    movq $1, %rcx            # k

.Lk_loop:
    cmpq %r14, %rcx
    jge .Ldone_k

    # Compute index: rdx + rcx
    leaq (%rdx,%rcx), %r11   # current index

    # Neighbor indices:
    # i-1: index - n*n
    movq %r11, %rax
    subq %r10, %rax
    # i+1: index + n*n
    movq %r11, %rsi
    addq %r10, %rsi
    # j-1: index - n
    movq %r11, %rdi
    subq %r14, %rdi
    # j+1: index + n
    movq %r11, %r8
    addq %r14, %r8

    # Load current A value
    movsd (%r11), %xmm0

    # Load 6 neighbors
    movsd (%rax), %xmm1      # A[i-1,j,k]
    movsd (%rsi), %xmm2      # A[i+1,j,k]
    movsd (%rdi), %xmm3      # A[i,j-1,k]
    movsd (%r8), %xmm4       # A[i,j+1,k]
    movsd -8(%r11), %xmm5    # A[i,j,k-1]
    movsd 8(%r11), %xmm6     # A[i,j,k+1]

    # Sum all neighbors
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    addsd %xmm5, %xmm0
    addsd %xmm6, %xmm0       # xmm0 = current + sum of neighbors

    # Calculate 6*current and subtract
    movsd (%r11), %xmm1
    movsd .L6(%rip), %xmm2
    mulsd %xmm2, %xmm1       # 6*current
    subsd %xmm1, %xmm0       # sum - 6*current

    # Multiply by 0.125
    mulsd .Lconst(%rip), %xmm0

    # Add current (since we started with current, this is correct)
    # Actually xmm0 already has current + sum - 6*current = sum - 5*current
    # We need current + 0.125*(sum - 6*current)
    # So: current + 0.125*(sum - 6*current) = 0.125*sum + current - 0.75*current = 0.125*sum + 0.25*current
    # Let's rebuild properly:
    # We had xmm0 = sum of all (current + 6 neighbors)
    # We want: current + 0.125*(6neighbors - 6*current) = current + 0.125*(sum - 7*current)
    # = 0.125*sum + current - 0.875*current = 0.125*sum + 0.125*current
    # = 0.125 * (sum + current)
    # So let's redo this:
    
    # Reload current for final calculation
    movsd (%r11), %xmm1
    # xmm0 currently = sum of all 7 (current + 6 neighbors)
    mulsd .Lconst(%rip), %xmm0   # 0.125 * sum
    mulsd .Lconst(%rip), %xmm1   # 0.125 * current
    addsd %xmm1, %xmm0           # 0.125*(sum + current)
    
    # Store to B
    movq %r9, %rax               # B pointer
    addq %r11, %rax
    movsd %xmm0, (%rax)

    incq %rcx
    jmp .Lk_loop

.Ldone_k:
    incq %rbx
    jmp .Lj_loop

.Ldone_j:
    incq %rbp
    jmp .Li_loop

.Ldone_i:
    # restore pointers
    popq %r12
    popq %r13
    
    # swap A and B
    xchgq %r13, %r12
    
    # do same update B->A using same code pattern (repeat the update inline)
    # We'll use a small macro-like approach by jumping to a common label
    
    pushq %r13
    pushq %r12
    
    movq %r13, %r8           # save A pointer
    movq %r12, %r9           # save B pointer
    
    # loop i from 1 to n-2
    movq $1, %rbp            # i
.Li_loop2:
    cmpq %r14, %rbp
    jge .Ldone_i2

    movq $1, %rbx            # j
.Lj_loop2:
    cmpq %r14, %rbx
    jge .Ldone_j2

    movq %rbp, %rax
    imulq %r10, %rax         # i*n*n
    movq %rbx, %rdx
    imulq %r14, %rdx         # j*n
    addq %rax, %rdx

    movq $1, %rcx            # k

.Lk_loop2:
    cmpq %r14, %rcx
    jge .Ldone_k2

    leaq (%rdx,%rcx), %r11   # current index

    movq %r11, %rax
    subq %r10, %rax
    movq %r11, %rsi
    addq %r10, %rsi
    movq %r11, %rdi
    subq %r14, %rdi
    movq %r11, %r8
    addq %r14, %r8

    movsd (%r11), %xmm0
    movsd (%rax), %xmm1
    movsd (%rsi), %xmm2
    movsd (%rdi), %xmm3
    movsd (%r8), %xmm4
    movsd -8(%r11), %xmm5
    movsd 8(%r11), %xmm6

    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    addsd %xmm5, %xmm0
    addsd %xmm6, %xmm0

    # 0.125 * (sum + current)
    mulsd .Lconst(%rip), %xmm0
    movsd (%r11), %xmm1
    mulsd .Lconst(%rip), %xmm1
    addsd %xmm1, %xmm0

    movq %r9, %rax
    addq %r11, %rax
    movsd %xmm0, (%rax)

    incq %rcx
    jmp .Lk_loop2

.Ldone_k2:
    incq %rbx
    jmp .Lj_loop2

.Ldone_j2:
    incq %rbp
    jmp .Li_loop2

.Ldone_i2:
    # restore pointers
    popq %r12
    popq %r13
    
    # swap back
    xchgq %r13, %r12

    decq %r15
    jnz .Lt_loop

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.L6:
    .double 6.0
.Lconst:
    .double 0.125

    .size heat3d, .-heat3d
