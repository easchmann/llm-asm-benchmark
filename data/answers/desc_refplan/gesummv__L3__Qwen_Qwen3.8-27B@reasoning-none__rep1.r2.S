    .text
    .globl gesummv
    .type  gesummv, @function
    .p2align 4

gesummv:
    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta

    push   rbx
    push   r12
    push   r13
    push   r14
    push   r15

    mov    r12, rdi          # r12 = n
    mov    rbx, rdi          # rbx = n

    test   r12, r12
    jle    .Ldone

    # r13 = A, r14 = B
    mov    r13, rsi
    mov    r14, rdx

    # r15 = row index i, starting at 0
    xor    r15, r15

    # Precompute n*8 for row advancement
    lea    rax, [r12*8]
    mov    rcx, rax          # rcx = n*8 (row stride in bytes)

.Lrow_loop:
    # r13 points to start of row i of A
    # r14 points to start of row i of B

    # Initialize accumulators
    vpxor    ymm2, ymm2, ymm2  # ymm2 = 0 (sum for A*x)
    vpxor    ymm3, ymm3, ymm3  # ymm3 = 0 (sum for B*x)

    # Vector part: j from 0 to (n & ~3) - 1, step 4
    # Compute vector bound
    mov    rax, r12
    and    rax, rax, -4      # rax = n & ~3

    xor    rdx, rdx          # rdx = j (column index)

.Lvec_inner:
    cmp    rdx, rax
    jge    .Lscalar_inner

    # rdx = j, byte offset = rdx*8
    vmovupd ymm4, [r13 + rdx*8]
    vmovupd ymm5, [r8 + rdx*8]
    vmulpd  ymm5, ymm4, ymm5
    vaddpd  ymm2, ymm2, ymm5

    vmovupd ymm4, [r14 + rdx*8]
    vmovupd ymm5, [r8 + rdx*8]
    vmulpd  ymm5, ymm4, ymm5
    vaddpd  ymm3, ymm3, ymm5

    add    rdx, 4
    jmp    .Lvec_inner

.Lscalar_inner:
    cmp    rdx, rbx          # compare j with n
    jge    .Lreduce

    # Scalar part
    movsd  xmm4, [r13 + rdx*8]
    movsd  xmm5, [r8 + rdx*8]
    mulsd  xmm5, xmm4, xmm5
    vaddpd  ymm2, ymm2, xmm5

    movsd  xmm4, [r14 + rdx*8]
    movsd  xmm5, [r8 + rdx*8]
    mulsd  xmm5, xmm4, xmm5
    vaddpd  ymm3, ymm3, xmm5

    add    rdx, 1
    jmp    .Lscalar_inner

.Lreduce:
    # Reduce ymm2 to scalar
    vextractf128 xmm5, ymm2, 1
    vaddpd     xmm5, xmm2, xmm5
    vshufpd    xmm6, xmm5, xmm5, 1
    vaddsd     xmm4, xmm5, xmm6
    # xmm4 = sum_A

    # Reduce ymm3 to scalar
    vextractf128 xmm5, ymm3, 1
    vaddpd     xmm5, xmm3, xmm5
    vshufpd    xmm6, xmm5, xmm5, 1
    vaddsd     xmm5, xmm5, xmm6
    # xmm5 = sum_B

    # y[i] = alpha * sum_A + beta * sum_B
    mulsd  xmm4, xmm0, xmm4
    mulsd  xmm5, xmm1, xmm5
    addsd  xmm4, xmm5, xmm4

    # Store to y[r15]
    movsd  [r9 + r15*8], xmm4

    # Advance to next row
    add    r13, rcx
    add    r14, rcx
    inc    r15

    cmp    r15, r12
    jl     .Lrow_loop

.Ldone:
    vzeroupper
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbx
    ret
    .size gesummv, .-gesummv
