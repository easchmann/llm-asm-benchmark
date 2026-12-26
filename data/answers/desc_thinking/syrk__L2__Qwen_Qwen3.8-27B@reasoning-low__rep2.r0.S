    .globl syrk
    .type syrk, @function
    .text

syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %rbx      # rbx = n
    movq    %rsi, %r12      # r12 = m
    movq    %r8,  %r13      # r13 = C
    movq    %r9,  %r14      # r14 = A

    subq    $16, %rsp
    movsd   %rdx, -8(%rsp)   # alpha
    movsd   %rcx, -16(%rsp)  # beta

    xorq    %r15, %r15       # i = 0

.Louter:
    xorq    %rdi, %rdi       # j = 0

    # rax = &A[i][0] = A + i * m * 8
    movq    %r12, %rax
    imulq   %r15, %rax
    salq    $3, %rax
    addq    %r14, %rax

.Lmiddle:
    # rcx = &A[j][0] = A + j * m * 8
    movq    %r12, %rcx
    imulq   %rdi, %rcx
    salq    $3, %rcx
    addq    %r14, %rcx

    # Compute dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k]
    leaq    (%rax), %rsi
    vpxor   %ymm0, %ymm0     # 256-bit accumulator (4 lanes)
    vpxor   %xmm2, %xmm2     # scalar remainder accumulator

    movq    %r12, %r8
    movq    %r12, %rdx
    andq    $3, %r8          # r8 = m % 4
    shrq    $2, %rdx         # rdx = m / 4

.Ldot4:
    vmovupd (%rsi), %ymm1
    vmulupd (%rcx), %ymm1
    vaddpd  %ymm1, %ymm0
    addq    $32, %rsi
    addq    $32, %rcx
    decq    %rdx
    jnz     .Ldot4

.Ldot_rem:
    vmulsd  (%rsi), %xmm3
    vmulsd  (%rcx), %xmm3
    vaddsd  %xmm3, %xmm2
    addq    $8, %rsi
    addq    $8, %rcx
    decq    %r8
    jnz     .Ldot_rem

    # Horizontal sum of ymm0 (4 lanes) + scalar remainder
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0     # xmm0 = [a+c, b+d]
    vshufpd $0x1, %xmm0, %xmm1  # xmm1 = [b+d, a+c]
    vaddsd  %xmm1, %xmm0     # xmm0[0] = a+b+c+d
    vaddsd  %xmm2, %xmm0     # xmm0[0] = full dot product

    # &C[i][j] = C + (i*n + j) * 8
    movq    %rbx, %rax
    imulq   %r15, %rax
    addq    %rdi, %rax
    salq    $3, %rax
    addq    %r13, %rax

    # C[i][j] = alpha * dot + beta * C[i][j]
    vmulsd  -8(%rsp), %xmm0   # xmm0 = alpha * dot
    vmovsd  (%rax), %xmm4
    vmulsd  -16(%rsp), %xmm4  # xmm4 = beta * C[i][j]
    vaddsd  %xmm4, %xmm0
    vmovsd  %xmm0, (%rax)

    # Next j
    incq    %rdi
    cmpq    %r15, %rdi
    jle     .Lmiddle

    # Next i
    incq    %r15
    cmpq    %rbx, %r15
    jl      .Louter

    addq    $16, %rsp
    vzeroupper
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size syrk, .-syrk
