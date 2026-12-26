    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %r13          # tsteps
    movq %rsi, %r12          # n
    movq %rdx, %rbp          # A base
    movq %rcx, %r8           # B base

    # Compute loop bounds: n-2
    movq %r12, %r14          # n
    subq $2, %r14            # n-2 (interior bound)

    # Compute strides
    movq %r12, %rax
    shlq $3, %rax            # n*8 = stride_j
    movq %rax, %r10          # r10 = stride_j
    
    imulq %r12, %rax         # n*n*8
    movq %rax, %r11          # r11 = stride_i

    xorq %r15, %r15          # t counter
.Lt_loop:
    cmpq %r13, %r15
    jge .Lend

    # Phase 1: Compute B from A
    movq $1, %rbx            # i = 1
.Li1:
    cmpq %r14, %rbx
    jg .Lp1_done
    
    movq $1, %rcx            # j = 1
.Lj1:
    cmpq %r14, %rcx
    jg .Lnext_i1
    
    # Compute base index for (i,j,1)
    movq %rbx, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    imulq %r12, %rax
    addq $1, %rax            # +1 for k=1
    shlq $3, %rax            # *8 for bytes
    
    # Pointers
    movq %rbp, %rsi          # A pointer
    addq %rax, %rsi          # A[i][j][k=1]
    movq %r8, %rdi           # B pointer
    addq %rax, %rdi          # B[i][j][k=1]
    
    movq $1, %rdx            # k = 1
.Lk1:
    cmpq %r14, %rdx
    jg .Lk1_done
    
    # Load center A[i][j][k]
    movsd (%rsi), %xmm7      # center = A[i][j][k]
    
    # Compute 2*center
    movsd %xmm7, %xmm6
    addsd %xmm6, %xmm6       # xmm6 = 2*center
    
    # i+1 neighbor
    movq %rbx, %r9
    incq %r9
    # compute A[i+1][j][k]
    movq %r9, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    imulq %r12, %rax
    addq %rdx, %rax
    shlq $3, %rax
    movq %rbp, %r9
    addq %rax, %r9
    movsd (%r9), %xmm0       # xmm0 = A[i+1][j][k]
    
    # i-1 neighbor
    movq %rbx, %r9
    decq %r9
    movq %r9, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    imulq %r12, %rax
    addq %rdx, %rax
    shlq $3, %rax
    movq %rbp, %r9
    addq %rax, %r9
    movsd (%r9), %xmm1       # xmm1 = A[i-1][j][k]
    
    # i-term: (A[i+1] - 2*center + A[i-1]) * 0.125
    subsd %xmm6, %xmm0       # A[i+1] - 2*center
    addsd %xmm1, %xmm0       # + A[i-1]
    mulsd .LC1(%rip), %xmm0  # * 0.125
    
    # j+1 neighbor
    movq %rcx, %r9
    incq %r9
    movq %rbx, %rax
    imulq %r12, %rax
    addq %r9, %rax
    imulq %r12, %rax
    addq %rdx, %rax
    shlq $3, %rax
    movq %rbp, %r9
    addq %rax, %r9
    movsd (%r9), %xmm2       # xmm2 = A[i][j+1][k]
    
    # j-1 neighbor
    movq %rcx, %r9
    decq %r9
    movq %rbx, %rax
    imulq %r12, %rax
    addq %r9, %rax
    imulq %r12, %rax
    addq %rdx, %rax
    shlq $3, %rax
    movq %rbp, %r9
    addq %rax, %r9
    movsd (%r9), %xmm3       # xmm3 = A[i][j-1][k]
    
    # j-term: (A[i][j+1] - 2*center + A[i][j-1]) * 0.125
    subsd %xmm6, %xmm2       # A[i][j+1] - 2*center
    addsd %xmm3, %xmm2       # + A[i][j-1]
    mulsd .LC1(%rip), %xmm2  # * 0.125
    addsd %xmm2, %xmm0       # add to i-term
    
    # k+1 neighbor (just next element)
    movsd 8(%rsi), %xmm4     # A[i][j][k+1]
    
    # k-1 neighbor (previous element)
    movsd -8(%rsi), %xmm5    # A[i][j][k-1]
    
    # k-term: (A[i][j][k+1] - 2*center + A[i][j][k-1]) * 0.125
    subsd %xmm6, %xmm4       # A[i][j][k+1] - 2*center
    addsd %xmm5, %xmm4       # + A[i][j][k-1]
    mulsd .LC1(%rip), %xmm4  # * 0.125
    addsd %xmm4, %xmm0       # add to partial sum
    
    # Add center
    addsd %xmm7, %xmm0       # final result
    
    # Store to B
    movsd %xmm0, (%rdi)
    
    # Advance pointers and k
    addq $8, %rsi
    addq $8, %rdi
    incq %rdx
    jmp .Lk1
    
.Lk1_done:
    incq %rcx
    jmp .Lj1
.Lnext_i1:
    incq %rbx
    jmp .Li1
.Lp1_done:

    # Phase 2: Compute A from B (swap roles)
    movq $1, %rbx            # i = 1
.Li2:
    cmpq %r14, %rbx
    jg .Lp2_done
    
    movq $1, %rcx            # j = 1
.Lj2:
    cmpq %r14, %rcx
    jg .Lnext_i2
    
    # Compute base index for (i,j,1)
    movq %rbx, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    imulq %r12, %rax
    addq $1, %rax            # +1 for k=1
    shlq $3, %rax            # *8 for bytes
    
    # Pointers - source is B, dest is A
    movq %r8, %rsi           # B pointer
    addq %rax, %rsi          # B[i][j][k=1]
    movq %rbp, %rdi          # A pointer
    addq %rax, %rdi          # A[i][j][k=1]
    
    movq $1, %rdx            # k = 1
.Lk2:
    cmpq %r14, %rdx
    jg .Lk2_done
    
    # Load center B[i][j][k]
    movsd (%rsi), %xmm7      # center = B[i][j][k]
    
    # Compute 2*center
    movsd %xmm7, %xmm6
    addsd %xmm6, %xmm6       # xmm6 = 2*center
    
    # i+1 neighbor
    movq %rbx, %r9
    incq %r9
    movq %r9, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    imulq %r12, %rax
    addq %rdx, %rax
    shlq $3, %rax
    movq %r8, %r9
    addq %rax, %r9
    movsd (%r9), %xmm0       # xmm0 = B[i+1][j][k]
    
    # i-1 neighbor
    movq %rbx, %r9
    decq %r9
    movq %r9, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    imulq %r12, %rax
    addq %rdx, %rax
    shlq $3, %rax
    movq %r8, %r9
    addq %rax, %r9
    movsd (%r9), %xmm1       # xmm1 = B[i-1][j][k]
    
    # i-term
    subsd %xmm6, %xmm0
    addsd %xmm1, %xmm0
    mulsd .LC1(%rip), %xmm0
    
    # j+1 neighbor
    movq %rcx, %r9
    incq %r9
    movq %rbx, %rax
    imulq %r12, %rax
    addq %r9, %rax
    imulq %r12, %rax
    addq %rdx, %rax
    shlq $3, %rax
    movq %r8, %r9
    addq %rax, %r9
    movsd (%r9), %xmm2       # xmm2 = B[i][j+1][k]
    
    # j-1 neighbor
    movq %rcx, %r9
    decq %r9
    movq %rbx, %rax
    imulq %r12, %rax
    addq %r9, %rax
    imulq %r12, %rax
    addq %rdx, %rax
    shlq $3, %rax
    movq %r8, %r9
    addq %rax, %r9
    movsd (%r9), %xmm3       # xmm3 = B[i][j-1][k]
    
    # j-term
    subsd %xmm6, %xmm2
    addsd %xmm3, %xmm2
    mulsd .LC1(%rip), %xmm2
    addsd %xmm2, %xmm0
    
    # k+1 and k-1 neighbors
    movsd 8(%rsi), %xmm4     # B[i][j][k+1]
    movsd -8(%rsi), %xmm5    # B[i][j][k-1]
    
    # k-term
    subsd %xmm6, %xmm4
    addsd %xmm5, %xmm4
    mulsd .LC1(%rip), %xmm4
    addsd %xmm4, %xmm0
    
    # Add center
    addsd %xmm7, %xmm0
    
    # Store to A
    movsd %xmm0, (%rdi)
    
    # Advance pointers and k
    addq $8, %rsi
    addq $8, %rdi
    incq %rdx
    jmp .Lk2
    
.Lk2_done:
    incq %rcx
    jmp .Lj2
.Lnext_i2:
    incq %rbx
    jmp .Li2
.Lp2_done:

    incq %r15
    jmp .Lt_loop

.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.section .rodata
.LC1: .double 0.125

.text
.Lfe1:
    .size heat3d, .Lfe1 - heat3d
