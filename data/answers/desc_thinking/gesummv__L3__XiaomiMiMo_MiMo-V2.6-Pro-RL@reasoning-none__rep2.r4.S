    .text
    .globl gesummv
gesummv:
    # System V Calling Convention:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8  = x
    # r9  = y

    # For each row i in [0, n):
    #   tmp[i] = alpha * sum_j(A[i*n+j] * x[j])
    #   y[i]   = beta  * sum_j(B[i*n+j] * x[j]) + tmp[i]

    # Outer loop counter: i = 0
    xorq %r10, %r10            # r10 = i

.Lrow_loop:
    cmpq %rdi, %r10
    jge .Ldone

    # Compute row offset in bytes: i * n * 8
    movq %r10, %rax
    imulq %rdi, %rax           # rax = i * n
    shlq $3, %rax              # rax = i * n * 8

    # Compute pointer to row i of A and B
    leaq (%rsi,%rax), %r11     # r11 = &A[i][0]
    leaq (%rdx,%rax), %r12     # r12 = &B[i][0]

    # Initialize accumulators for dot products
    vxorpd %ymm2, %ymm2, %ymm2  # accA = 0 (for A*x sum)
    vxorpd %ymm3, %ymm3, %ymm3  # accB = 0 (for B*x sum)

    # Inner loop over j, vectorized (4 doubles at a time)
    xorq %r13, %r13            # r13 = j (element index)

    movq %rdi, %rax
    shrq $2, %rax              # rax = n / 4
    testq %rax, %rax
    jz .Lscalar_inner

.Lvec_inner:
    decq %rax
    movq %rax, %r14
    shlq $5, %r14              # byte offset = j * 32

    vmovupd (%r11,%r14), %ymm4  # load A[i][j..j+3]
    vmovupd (%r8,%r14), %ymm5   # load x[j..j+3]
    vfmadd231pd %ymm5, %ymm4, %ymm2  # accA += A[i][..] * x[..]

    vmovupd (%r12,%r14), %ymm6  # load B[i][j..j+3]
    vfmadd231pd %ymm5, %ymm6, %ymm3  # accB += B[i][..] * x[..]

    testq %rax, %rax
    jnz .Lvec_inner

    # Move element index forward
    movq %rdi, %r13
    shrq $2, %r13
    shlq $2, %r13              # r13 = (n / 4) * 4

.Lscalar_inner:
    cmpq %rdi, %r13
    jge .Lreduce

    movq %r13, %r14
    shlq $3, %r14

    movsd (%r11,%r14), %xmm4   # A[i][j]
    movsd (%r8,%r14), %xmm5    # x[j]
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm2         # accA += A[i][j] * x[j]

    movsd (%r12,%r14), %xmm6   # B[i][j]
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm3         # accB += B[i][j] * x[j]

    incq %r13
    jmp .Lscalar_inner

.Lreduce:
    # Horizontal sum of accA (ymm2) and accB (ymm3)
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm5
    vaddsd %xmm5, %xmm2, %xmm2   # xmm2 = sum of A*x

    vextractf128 $1, %ymm3, %xmm6
    vaddpd %xmm6, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm7
    vaddsd %xmm7, %xmm3, %xmm3   # xmm3 = sum of B*x

    # tmp[i] = alpha * sum_A
    movsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4
    movq %r10, %r14
    shlq $3, %r14
    movsd %xmm4, (%rcx,%r14)

    # y[i] = beta * sum_B + tmp[i]
    mulsd %xmm1, %xmm3
    addsd %xmm4, %xmm3
    movsd %xmm3, (%r9,%r14)

    # Next row
    incq %r10
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    ret

# Mark stack as non-executable
    .section .note.GNU-stack,"",@progbits
