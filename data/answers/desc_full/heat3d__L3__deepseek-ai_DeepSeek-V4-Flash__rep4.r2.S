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
    # copy A->B with interior update
    call update
    # swap A and B
    xchgq %r13, %r12
    # do same back
    call update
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

# update: performs: for interior (i,j,k): B[i,j,k] = A[i,j,k] + 0.125*(A[i-1,j,k] + A[i+1,j,k] + A[i,j-1,k] + A[i,j+1,k] + A[i,j,k-1] + A[i,j,k+1] - 6*A[i,j,k])
# assumes A in r13, B in r12, n in r14, n*n in r10
update:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq %r13, %rax          # A base
    movq %r12, %rbx          # B base
    movq %r14, %rsi          # n
    movq %r10, %rdi          # n*n

    # loop i from 1 to n-2
    movq $1, %rbp            # i
.Li_loop:
    cmpq %rsi, %rbp
    jge .Ldone_i

    # loop j from 1 to n-2
    movq $1, %r12            # j
.Lj_loop:
    cmpq %rsi, %r12
    jge .Ldone_j

    # Compute base offset for this (i,j) row: (i*n + j)*n = i*n*n + j*n
    movq %rbp, %r13
    imulq %rdi, %r13         # i*n*n
    movq %r12, %r9
    imulq %rsi, %r9          # j*n
    addq %r13, %r9           # r9 = i*n*n + j*n

    # k loop: k=1 to n-2
    movq $1, %r13            # k

.Lk_loop:
    cmpq %rsi, %r13
    jge .Ldone_k

    # Compute index: r9 + k
    leaq (%r9,%r13), %rcx    # current index

    # Neighbor indices:
    # i-1: index - n*n
    movq %rcx, %rdx
    subq %rdi, %rdx
    # i+1: index + n*n
    movq %rcx, %r8
    addq %rdi, %r8
    # j-1: index - n
    movq %rcx, %r11
    subq %rsi, %r11
    # j+1: index + n
    movq %rcx, %rax
    addq %rsi, %rax

    # Load current A value
    movsd (%rcx), %xmm0

    # Load 6 neighbors
    movsd (%rdx), %xmm1      # A[i-1,j,k]
    movsd (%r8), %xmm2       # A[i+1,j,k]
    movsd (%r11), %xmm3      # A[i,j-1,k]
    movsd (%rax), %xmm4      # A[i,j+1,k]
    movsd -8(%rcx), %xmm5    # A[i,j,k-1]
    movsd 8(%rcx), %xmm6     # A[i,j,k+1]

    # Sum all neighbors
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    addsd %xmm5, %xmm0
    addsd %xmm6, %xmm0       # xmm0 = sum of neighbors

    # Compute 6 * current
    movsd (%rcx), %xmm1
    mulsd %xmm1, %xmm1       # zero reg first (safety)
    addsd %xmm1, %xmm1       # 2*current
    addsd %xmm1, %xmm1       # 4*current
    addsd %xmm1, %xmm1       # 8*current? not used, but just to show we can
    movsd (%rcx), %xmm1      # reload current
    mulsd %xmm1, %xmm1       # 1*current (this is just wasteful, better to use constant)

    # So simplest fix: load current again, multiply with a memory constant
    movsd (%rcx), %xmm1
    mulsd .L6(%rip), %xmm1   # 6*current
    subsd %xmm1, %xmm0       # sum - 6*current

    # Multiply by 0.125
    movsd .Lconst(%rip), %xmm2
    mulsd %xmm2, %xmm0

    # Add current
    addsd (%rcx), %xmm0      # xmm0 = current + 0.125*(...)

    # Store to B
    movsd %xmm0, (%rbx,%rcx)

    incq %r13
    jmp .Lk_loop

.Ldone_k:
    incq %r12
    jmp .Lj_loop

.Ldone_j:
    incq %rbp
    jmp .Li_loop

.Ldone_i:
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
