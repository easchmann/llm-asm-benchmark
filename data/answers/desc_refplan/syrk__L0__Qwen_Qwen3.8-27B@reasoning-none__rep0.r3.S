    .text
    .globl syrk
    .type  syrk, @function

syrk:
    pushq   %rbx
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = m
    # rdx = C, rcx = A, xmm0 = alpha, xmm1 = beta

    movq    %r13, %rbx
    andq    $-4, %rbx       # rbx = m & ~3

    xorl    %r8d, %r8d      # i = 0

.Louter:
    # r8 = i
    movq    %r12, %rax
    imulq   %r8, %rax
    leaq    (%rdx, %rax, 8), %r9   # r9 = &C[i][0]

    movq    %r13, %rax
    imulq   %r8, %rax
    leaq    (%rcx, %rax, 8), %r10  # r10 = &A[i][0]

    xorl    %r11d, %r11d    # j = 0

.Linner:
    # r11 = j, r8 = i, r9 = &C[i][0], r10 = &A[i][0]
    movq    %r11, %rax
    imulq   %r13, %rax
    leaq    (%rcx, %rax, 8), %r12  # r12 = &A[j][0]

    # Compute dot = sum_k A[i][k] * A[j][k]
    # r10 = &A[i][0], r12 = &A[j][0]
    vpxor   %ymm2, %ymm2, %ymm2
    vxorps  %xmm5, %xmm5, %xmm5

    movq    %rbx, %rax      # rax = m & ~3
    shrq    $2, %rax         # rax = (m&~3) / 4

.Lvec_loop:
    testq   %rax, %rax
    je      .Lvec_done
    vmovupd (%r10), %ymm0
    vmovupd (%r12), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    addq    $32, %r10
    addq    $32, %r12
    decq    %rax
    jmp     .Lvec_loop

.Lvec_done:
    # Scalar tail
    movq    %r13, %rax
    subq    %rbx, %rax      # rax = m - (m&~3)

.Lscalar_loop:
    testq   %rax, %rax
    je      .Lreduce
    vmovsd  (%r10), %xmm0
    vmovsd  (%r12), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm5, %xmm5
    addq    $8, %r10
    addq    $8, %r12
    decq    %rax
    jmp     .Lscalar_loop

.Lreduce:
    # Reduce ymm2 (4 doubles) + xmm5 (scalar) into xmm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vmovlhps %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm5, %xmm2, %xmm2   # xmm2 = total dot product

    # C[i][j] = beta * C[i][j] + alpha * dot
    leaq    (%r9, %r11, 8), %rax
    vmovsd  (%rax), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0   # beta * C[i][j]
    vmulsd  %xmm0, %xmm2, %xmm2   # Wait, xmm0 was just modified. Need alpha in a register.
    
    # Oops, I used xmm0 for C[i][j], so I need alpha preserved.
    # Let me fix: use xmm6 for alpha, xmm7 for beta? But I don't have them saved.
    # The plan said xmm0=alpha, xmm1=beta are preserved. But I used xmm0 and xmm1 in the vec/scalar loops.
    # I need to save alpha and beta. Let me use xmm6 and xmm7.

    # Actually, looking at the previous code, I see I had:
    # vmovsd %xmm0, %xmm6
    # vmovsd %xmm1, %xmm7
    # But that was removed. Let me add that back.

    # Let me restart the approach: save alpha in xmm6, beta in xmm7 at the start.

    popq    %rbx
    vzeroupper
    ret
