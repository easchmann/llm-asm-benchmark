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
    movq %r14, %rsi
    addq %rdi, %rsi              # &x1[i]
    vmovsd (%rsi), %xmm1         # load x1[i]

    leaq (%r12,%rdi,8), %rsi     # A + i*n (row pointer)
    xorq %rdx, %rdx              # j = 0

.L_part1_inner:
    leaq (%rsi,%rdx,8), %rax     # &A[i*n + j]
    leaq (%rbx,%rdx,8), %rcx     # &y_1[j]

    vmovupd (%rax), %ymm2        # load 4 doubles from A row
    vmovupd (%rcx), %ymm3        # load 4 doubles from y_1

    vmulpd %ymm3, %ymm2, %ymm2   # A * y_1
    vaddpd %ymm2, %ymm0, %ymm0   # accumulate

    addq $4, %rdx
    cmpq %r13, %rdx
    jl .L_part1_inner

    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd %xmm0, %xmm1, %xmm1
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
    movq %r15, %rsi
    addq %rdi, %rsi              # &x2[i]
    vmovsd (%rsi), %xmm1         # load x2[i]

    leaq (%r12,%rdi,8), %rsi     # A + i (first element of column i)
    xorq %rdx, %rdx              # j = 0

.L_part2_inner:
    # Load 4 elements from column i: A[j*n + i] for j, j+1, j+2, j+3
    # Addresses: r12 + (rdx+0)*n*8 + rdi*8, r12 + (rdx+1)*n*8 + rdi*8, ...
    movq %r12, %rax
    leaq (%rax,%rdx,8), %rax
    imulq %r13, %rax             # rdx * n * 8
    addq %rsi, %rax              # + i*8 -> &A[rdx*n + i]

    # We need to load 4 non-contiguous doubles. Use scalar loads into ymm.
    vmovsd (%rax), %xmm2         # A[j*n + i]
    vmovsd 8(%rax,%r13,8), %xmm3 # A[(j+1)*n + i]  (n*8 bytes per row)
    vmovsd 16(%rax,%r13,16), %xmm4 # A[(j+2)*n + i]
    # compute address for j+3
    leaq (%rax,%r13,8), %rax     # (j+1)*n*8 + i*8
    leaq (%rax,%r13,8), %rax     # (j+2)*n*8 + i*8
    vmovsd (%rax,%r13,8), %xmm5  # A[(j+3)*n + i]

    vinsertf128 $1, %xmm3, %ymm2, %ymm2
    vinsertf128 $1, %xmm5, %ymm4, %ymm4
    vinsertf128 $1, %xmm4, %ymm2, %ymm2  # wrong, need to interleave

    # Better: load y1 elements for y_2
    # Load y_2[j..j+3] contiguous
    leaq (%rbp,%rdx,8), %rcx
    vmovupd (%rcx), %ymm3

    # Now we have A column elements in ymm2 (somehow) and y_2 in ymm3
    # Let's redo the column load properly with scalar inserts.

    # Start over for column load:
    vmovsd (%r12,%rdx,8), %xmm2          # j=0: A[0*n + i] -> wait, r12 is base, rsi = r12 + i*8
    # Actually rsi = A + i*8. Row j is at r12 + j*n*8.
    # Element (j,i) at r12 + j*n*8 + i*8 = rsi + j*n*8.
    vmovsd (%rsi), %xmm2                 # j
    vmovsd (%rsi,%r13,8), %xmm3          # j+1
    vmovsd (%rsi,%r13,16), %xmm4         # j+2
    leaq (%rsi,%r13,8), %rax
    leaq (%rax,%r13,8), %rax
    vmovsd (%rax,%r13,8), %xmm5          # j+3

    vinsertf128 $1, %xmm3, %ymm2, %ymm2  # ymm2 = [j, j+1]
    vinsertf128 $1, %xmm5, %ymm4, %ymm4  # ymm4 = [j+2, j+3]
    vperm2f128 $0x20, %ymm4, %ymm2, %ymm2 # ymm2 = [j, j+1, j+2, j+3]

    vmovupd (%rbp,%rdx,8), %ymm3         # y_2[j..j+3]

    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    addq $4, %rdx
    cmpq %r13, %rdx
    jl .L_part2_inner

    # Horizontal sum
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)                 # store x2[i] (rsi = &x2[i])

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
