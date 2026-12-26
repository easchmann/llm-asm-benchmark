    .text
    .globl syrk
    .type  syrk, @function

syrk:
    # System V: rdi=n, rsi=m, rdx=C, rcx=A, xmm0=alpha, xmm1=beta
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      # n
    movq    %rsi, %r13      # m
    movq    %rdx, %r14      # C base
    movq    %rcx, %r15      # A base

    # Save alpha and beta
    movsd   %xmm0, %xmm6    # xmm6 = alpha
    movsd   %xmm1, %xmm7    # xmm7 = beta

    movq    %r13, %rbx
    andq    $-4, %rbx       # rbx = m & ~3

    xorl    %r8d, %r8d      # i = 0

.Louter_loop:
    # r8 = i
    movq    %r12, %rax
    imulq   %r8, %rax
    leaq    (, %rax, 8), %r9   # r9 = &C[i][0]

    movq    %r13, %rax
    imulq   %r8, %rax
    leaq    (, %rax, 8), %r10  # r10 = &A[i][0]

    xorl    %r11d, %r11d    # j = 0

.Linner_loop:
    # r11 = j
    movq    %r13, %rax
    imulq   %r11, %rax
    leaq    (, %rax, 8), %r11p  # r11p = &A[j][0]

    # Dot product: sum A[i][k]*A[j][k] for k=0..m-1
    vpxor   %ymm2, %ymm2, %ymm2
    vxorps  %xmm5, %xmm5, %xmm5

    movq    %r10, %r13t     # r13t = A row i ptr
    movq    %r11p, %r14t    # r14t = A row j ptr
    movq    %rbx, %rax      # rax = m & ~3

.Ldot_vec:
    cmpq    $4, %rax
    jl      .Ldot_vec_done
    vmovupd (%r13t), %ymm0
    vmovupd (%r14t), %ymm1
    vpmulsd %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    addq    $32, %r13t
    addq    $32, %r14t
    subq    $4, %rax
    jmp     .Ldot_vec

.Ldot_vec_done:
    movq    %r13, %rax
    subq    %rbx, %rax      # rax = scalar count

.Ldot_scalar:
    cmpq    $0, %rax
    je      .Ldot_reduce
    movsd   (%r13t), %xmm0
    movsd   (%r14t), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm5, %xmm5
    addq    $8, %r13t
    addq    $8, %r14t
    subq    $1, %rax
    jmp     .Ldot_scalar

.Ldot_reduce:
    vextractf128 $1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovlo  %ymm2, %xmm2
    vmovlhps %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm5, %xmm2, %xmm2
    # xmm2 = dot product

    # C[i][j] = beta*C[i][j] + alpha*dot
    movq    %r11, %rax
    leaq    (%r9, %rax, 8), %rax

    movsd   (%rax), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0    # beta * C[i][j]
    vmulsd  %xmm6, %xmm2, %xmm2    # alpha * dot
    vaddsd  %xmm2, %xmm0, %xmm0    # sum
    movsd   %xmm0, (%rax)

    addq    $1, %r11
    cmpq    %r8, %r11
    jle     .Linner_loop

    addq    $1, %r8
    cmpq    %r12, %r8
    jl      .Louter_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret
