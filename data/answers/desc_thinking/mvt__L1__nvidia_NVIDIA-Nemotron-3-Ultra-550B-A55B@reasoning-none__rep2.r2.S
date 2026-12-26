.text
.globl mvt
.type mvt, @function
mvt:
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8  = y_2
    # r9  = A

    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r13       # n
    movq %rsi, %r14       # x1
    movq %rdx, %r15       # x2
    movq %rcx, %rbx       # y_1
    movq %r8, %rbp        # y_2
    movq %r9, %r12        # A

    # Part 1: x1 += A * y_1 (row-major matrix-vector product)
    testq %r13, %r13
    jle .L_part1_done

    xorq %rdi, %rdi       # i = 0

.L_part1_outer:
    vxorpd %ymm0, %ymm0, %ymm0   # sum = 0
    leaq (%r14,%rdi,8), %rsi     # &x1[i]
    vmovsd (%rsi), %xmm1         # load x1[i]

    movq %rdi, %r10
    imulq %r13, %r10             # r10 = i * n
    leaq (%r12,%r10,8), %rsi     # rsi = &A[i*n] (row pointer)

    xorq %rdx, %rdx              # j = 0

.L_part1_inner:
    vmovupd (%rsi,%rdx,8), %ymm2        # load 4 doubles from A row
    vmovupd (%rbx,%rdx,8), %ymm3        # load 4 doubles from y_1

    vmulpd %ymm3, %ymm2, %ymm2          # A * y_1
    vaddpd %ymm2, %ymm0, %ymm0          # accumulate

    addq $4, %rdx
    cmpq %r13, %rdx
    jl .L_part1_inner

    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd %xmm0, %xmm1, %xmm1
    leaq (%r14,%rdi,8), %rsi     # &x1[i]
    vmovsd %xmm1, (%rsi)         # store x1[i]

    incq %rdi
    cmpq %r13, %rdi
    jl .L_part1_outer

.L_part1_done:

    # Part 2: x2 += A^T * y_2 (column access)
    testq %r13, %r13
    jle .L_part2_done

    xorq %rdi, %rdi       # i = 0

.L_part2_outer:
    vxorpd %ymm0, %ymm0, %ymm0   # sum = 0
    leaq (%r15,%rdi,8), %rsi     # &x2[i]
    vmovsd (%rsi), %xmm1         # load x2[i]

    leaq (%r12,%rdi,8), %rsi     # rsi = &A[i] (first element of column i)

    # Compute row stride in bytes: n * 8
    movq %r13, %r10
    shlq $3, %r10                # r10 = n * 8

    xorq %rax, %rax              # byte offset = 0
    xorq %rdx, %rdx              # j = 0

.L_part2_inner:
    # Load 4 elements from column i: A[j*n + i] for j, j+1, j+2, j+3
    # Addresses: rsi + rax, rsi + rax + r10, rsi + rax + 2*r10, rsi + rax + 3*r10
    vmovsd (%rsi,%rax), %xmm2            # j
    vmovsd %r10, %xmm3                   # dummy, will be overwritten
    vmovsd (%rsi,%rax,%r10), %xmm3       # j+1

    leaq (%r10,%r10), %r11               # r11 = 2 * stride
    vmovsd (%rsi,%rax,%r11), %xmm4       # j+2

    leaq (%r10,%r11), %r11               # r11 = 3 * stride
    vmovsd (%rsi,%rax,%r11), %xmm5       # j+3

    # Pack into ymm2: [j, j+1, j+2, j+3]
    vinsertf128 $1, %xmm3, %ymm2, %ymm2  # ymm2 = [j, j+1]
    vmovapd %xmm4, %xmm6
    vinsertf128 $1, %xmm5, %ymm6, %ymm6  # ymm6 = [j+2, j+3]
    vperm2f128 $0x20, %ymm6, %ymm2, %ymm2  # ymm2 = [j, j+1, j+2, j+3]

    # Load y_2[j..j+3] contiguous
    vmovupd (%rbp,%rdx,8), %ymm3

    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    addq $4, %rdx
    leaq (%rax,%r10,4), %rax   # rax += 4 * stride
    cmpq %r13, %rdx
    jl .L_part2_inner

    # Horizontal sum
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd %xmm0, %xmm1, %xmm1
    leaq (%r15,%rdi,8), %rsi   # &x2[i]
    vmovsd %xmm1, (%rsi)       # store x2[i]

    incq %rdi
    cmpq %r13, %rdi
    jl .L_part2_outer

.L_part2_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size mvt, .-mvt
