    .globl syrk
    .text
    .p2align 4
syrk:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    # rdi = n, rsi = m, rdx = C, rcx = A, xmm0 = alpha, xmm1 = beta

    movq    %rdi, %r14            # r14 = n
    movq    %rsi, %r15            # r15 = m
    andq    $-4, %r15
    # We need m_aligned separately, let's use r13 for m_aligned
    movq    %rsi, %r13
    andq    $-4, %r13             # r13 = m & ~3

    movq    %rdx, %rbp            # rbp = C base
    movq    %rcx, %r8             # r8 = A base

    # Precompute strides in bytes
    # n_bytes = n * 8
    # m_bytes = m * 8
    movq    %r14, %r11
    shlq    $3, %r11              # r11 = n * 8
    movq    %r15, %r10
    shlq    $3, %r10              # r10 = m * 8

    # i loop counter
    xorq    %r12, %r12            # r12 = i

.Louter:
    cmpq    %r14, %r12
    jge     .Ldone

    # C[i] pointer: rbp + i * (n*8)
    leaq    0(%rbp), %r9
    movq    %r12, %rax
    imulq   %r11, %rax
    leaq    (%rbp, %rax, 1), %r9  # r9 = &C[i][0]

    # A[i] pointer: r8 + i * (m*8)
    movq    %r12, %rax
    imulq   %r10, %rax
    leaq    (%r8, %rax, 1), %r9   # r9 = &A[i][0] -- wait, we overwrote r9. Let's use r11 for A[i]? No, r11 is stride.
    # Let's reorganize registers.

    # Let me restart with cleaner register usage.

    # I'll rewrite from scratch with a clearer plan.

    # pop all
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

# Let me do it properly in one go.

    .globl syrk
    .text
    .p2align 4
syrk:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    # Arguments:
    # rdi = n, rsi = m, rdx = C, rcx = A
    # xmm0 = alpha, xmm1 = beta

    # Save scalar args
    subq    $16, %rsp
    movsd   %xmm0, 0(%rsp)        # alpha
    movsd   %xmm1, 8(%rsp)        # beta

    movq    %rdi, %r14            # r14 = n
    movq    %rsi, %r13            # r13 = m
    movq    %rsi, %r15
    andq    $-4, %r15             # r15 = m & ~3 (for vector loop)

    movq    %rdx, %rbp            # rbp = C base
    movq    %rcx, %r12            # r12 = A base

    # Strides in bytes
    movq    %r14, %r11
    shlq    $3, %r11              # r11 = n * 8
    movq    %r13, %r10
    shlq    $3, %r10              # r10 = m * 8

    xorq    %r8, %r8              # r8 = i = 0

.Louter:
    cmpq    %r14, %r8
    jge     .Ldone

    # C_i = C + i * n * 8
    movq    %r8, %rax
    imulq   %r11, %rax
    leaq    (%rbp, %rax, 1), %r9  # r9 = &C[i][0]

    # A_i = A + i * m * 8
    movq    %r8, %rax
    imulq   %r10, %rax
    leaq    (%r12, %rax, 1), %r10 # r10 = &A[i][0]

    xorq    %r11, %r11            # r11 = j = 0

.Linner:
    cmpq    %r8, %r11
    ja      .Lnext_i

    # A_j = A + j * m * 8
    movq    %r11, %rax
    imulq   %r10, %rax
    leaq    (%r12, %rax, 1), %r14 # r14 = &A[j][0]

    # Dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k]
    # r10 = &A[i][0], r14 = &A[j][0]
    vzeroall %ymm2                # accumulator -- NO, vzeroall doesn't exist. Use vzeroall? No.
    # Actually, we can use vzeroall for ymm0-15? No, that's not right either.
    # Let's just zero ymm2 with vxorpd.

    vxorpd  %ymm2, %ymm2, %ymm2

    xorq    %rax, %rax            # rax = k * 8

    # Vector part
    cmpq    %r15, %rax
    jge     .Ldot_scalar

.Lvec_dot:
    vmovupd (%r10, %rax, 1), %ymm0
    vmovupd (%r14, %rax, 1), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    addq    $32, %rax
    cmpq    %r15, %rax
    jb      .Lvec_dot

    # Reduce ymm2 to scalar
    # ymm2 = [a, b, c, d]
    vmovhlps %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2   # xmm2 = [a+c, b+d]
    vshufpd $0x55, %xmm2, %xmm2, %xmm3  # xmm3 = [b+d, b+d]
    vaddsd  %xmm3, %xmm2, %xmm2   # xmm2 = (a+c) + (b+d)

    vzeroupper

.Ldot_scalar:
    # Scalar tail from r15 to m
    movq    %r15, %rax
    cmpq    %r13, %rax
    jge     .Lupdate_c

.Lscalar_dot:
    movsd   (%r10, %rax, 1), %xmm0
    movsd   (%r14, %rax, 1), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    addq    $8, %rax
    cmpq    %r13, %rax
    jb      .Lscalar_dot

.Lupdate_c:
    # C[i][j] = beta * C[i][j] + alpha * dot
    # C[i][j] is at r9 + j * 8
    movq    %r11, %rax
    shlq    $3, %rax
    leaq    (%r9, %rax, 1), %r13  # r13 = &C[i][j]

    movsd   8(%rsp), %xmm1        # beta
    movsd   0(%rsp), %xmm0        # alpha
    movsd   (%r13), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3   # beta * C[i][j]
    vmulsd  %xmm0, %xmm2, %xmm2   # alpha * dot
    vaddsd  %xmm2, %xmm3, %xmm3
    movsd   %xmm3, (%r13)
    vzeroupper

    incq    %r11
    jmp     .Linner

.Lnext_i:
    incq    %r8
    jmp     .Louter

.Ldone:
    addq    $16, %rsp
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
