    .globl mvt
    .type mvt, @function

mvt:
    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8  = y_2
    # %r9  = A

    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    mov %rdi, %r12       # r12 = n
    mov %rsi, %r13       # r13 = x1
    mov %rdx, %r14       # r14 = x2
    mov %rcx, %r15       # r15 = y_1
    mov %r8, %rbp        # rbp = y_2
    mov %r9, %rbx        # rbx = A

    cmp $0, %r12
    jle .Ldone

    # Part 1: for each i, x1[i] += sum_j A[i*n+j] * y_1[j]
    xor %r8, %r8         # r8 = i

.Lp1_outer:
    # Pointer to start of row i in A
    movq %r12, %rcx
    imul %r8, %rcx       # rcx = i * n
    shlq $3, %rcx        # rcx = i * n * 8
    leaq (%rbx, %rcx), %rcx  # rcx = &A[i*n]

    xorps %xmm0, %xmm0   # accumulator
    movq %r15, %r11      # r11 = &y_1[0]
    movq %r12, %r10      # r10 = j

.Lp1_inner:
    movsd (%rcx), %xmm1  # xmm1 = A[i*n+j]
    mulsd (%r11), %xmm1  # xmm1 = A[i*n+j] * y_1[j]
    addsd %xmm1, %xmm0   # xmm0 += xmm1

    addq $8, %rcx        # next element in row
    addq $8, %r11        # next element in y_1

    decq %r10
    jnz .Lp1_inner

    # x1[i] += xmm0
    movq %r8, %rcx
    shlq $3, %rcx
    leaq (%r13, %rcx), %rcx
    movsd (%rcx), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rcx)

    incq %r8
    cmpq %r12, %r8
    jl .Lp1_outer

    # Part 2: for each i, x2[i] += sum_j A[j*n+i] * y_2[j]
    xor %r8, %r8         # r8 = i

.Lp2_outer:
    xorps %xmm0, %xmm0
    movq %rbp, %r11      # r11 = &y_2[0]
    # For j=0, element is A[0*n + i] = A[i]
    movq %r8, %rcx
    shlq $3, %rcx
    leaq (%rbx, %rcx), %rcx  # rcx = &A[i]

    movq %r12, %r10      # r10 = j

.Lp2_inner:
    movsd (%rcx), %xmm1  # xmm1 = A[j*n+i]
    mulsd (%r11), %xmm1  # xmm1 = A[j*n+i] * y_2[j]
    addsd %xmm1, %xmm0

    # Next: A[(j+1)*n + i] = A[j*n+i] + n*8
    leaq (%rcx, %r12, 8), %rcx
    addq $8, %r11        # next element in y_2

    decq %r10
    jnz .Lp2_inner

    # x2[i] += xmm0
    movq %r8, %rcx
    shlq $3, %rcx
    leaq (%r14, %rcx), %rcx
    movsd (%rcx), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rcx)

    incq %r8
    cmpq %r12, %r8
    jl .Lp2_outer

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
