    .text
    .globl syrk
    .type  syrk, @function

syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = m
    # rdx = C, rcx = A, xmm0 = alpha, xmm1 = beta

    movq    %r13, %rbx
    andq    $-4, %rbx       # rbx = m & ~3

    vmovsd  %xmm0, %xmm6    # xmm6 = alpha
    vmovsd  %xmm1, %xmm7    # xmm7 = beta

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
    leaq    (%rcx, %rax, 8), %r14  # r14 = &A[j][0]

    # Compute dot = sum_k A[i][k] * A[j][k]
    # r10 = &A[i][0], r14 = &A[j][0]
    vpxor   %ymm2, %ymm2, %ymm2
    vxorps  %xmm3, %xmm3, %xmm3

    movq    %rbx, %rax      # rax = m & ~3
    shrq    $2, %rax         # rax = (m&~3) / 4

.Lvec_loop:
    testq   %rax, %rax
    je      .Lvec_done
    vmovupd (%r10), %ymm0
    vmovupd (%r14), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    addq    $32, %r10
    addq    $32, %r14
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
    vmovsd  (%r14), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm3, %xmm3
    addq    $8, %r10
    addq    $8, %r14
    decq    %rax
    jmp     .Lscalar_loop

.Lreduce:
    # Reduce ymm2 (4 doubles) + xmm3 (scalar) into xmm4
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2
    vmovlhps %xmm2, %xmm2, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm3, %xmm2, %xmm2   # xmm2 = total dot product

    # C[i][j] = beta * C[i][j] + alpha * dot
    # C[i][j] is at r9 + j*8
    movq    %r11, %rax
    leaq    (%r9, %rax, 8), %rax  # rax = &C[i][j]
    vmovsd  (%rax), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0   # beta * C[i][j]
    vmulsd  %xmm6, %xmm2, %xmm2   # alpha * dot
    vaddsd  %xmm0, %xmm2, %xmm2   # result
    vmovsd  %xmm2, (%rax)

    # j++
    addl    $1, %r11d
    cmpl    %r8d, %r11d
    jle     .Linner

    # i++
    addl    $1, %r8d
    cmpl    %r12d, %r8d
    jl      .Louter

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret
