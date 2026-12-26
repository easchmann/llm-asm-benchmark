    .text
    .globl mvt
    .type mvt, @function

mvt:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %rbx          # n
    movq    %rsi, %r12          # x1
    movq    %rdx, %r13          # x2
    movq    %rcx, %r14          # y_1
    movq    %r8,  %r15          # y_2
    movq    %r9,  %rbp          # A

    # ============ First loop: x1[i] += sum_j A[i][j] * y_1[j] ============
    xorq    %rdi, %rdi          # i = 0

.L1_outer:
    cmpq    %rbx, %rdi
    jae     .L2_setup

    # Row pointer for A[i][0]
    movq    %rdi, %rax
    imulq   %rbx, %rax
    leaq    (%rbp, %rax, 8), %r10   # &A[i][0]

    # Scalar accumulator — always initialized before the tail loop
    vxorpd  %xmm0, %xmm0, %xmm0

    # Number of elements processed in 4-wide vector chunks
    movq    %rbx, %rcx
    andq    $-4, %rcx           # rcx = n & ~3
    xorq    %rdx, %rdx          # j = 0
    testq   %rcx, %rcx
    jz      .L1_tail

    vxorpd  %ymm2, %ymm2, %ymm2

.L1_vec:
    vmovupd (%r10, %rdx, 8), %ymm3
    vmovupd (%r14, %rdx, 8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rdx
    cmpq    %rcx, %rdx
    jb      .L1_vec

    # Horizontal-reduce ymm2 -> xmm0
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm0

    # Tail: scalars from j = rcx .. n-1
.L1_tail:
    cmpq    %rbx, %rcx
    jae     .L1_store
    vmovsd  (%r10, %rcx, 8), %xmm1
    vmulsd  (%r14, %rcx, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .L1_tail

.L1_store:
    vaddsd  (%r12, %rdi, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r12, %rdi, 8)

    incq    %rdi
    jmp     .L1_outer

    # ============ Second loop: x2[i] += sum_j A[j][i] * y_2[j] ============
.L2_setup:
    xorq    %rdi, %rdi          # i = 0

.L2_outer:
    cmpq    %rbx, %rdi
    jae     .L_done

    vxorpd  %xmm0, %xmm0, %xmm0

    # &A[0][i], step by row_stride = 8*n bytes each iteration
    leaq    (%rbp, %rdi, 8), %r10
    movq    %rbx, %rax
    shlq    $3, %rax            # row stride in bytes
    xorq    %rcx, %rcx          # j = 0

.L2_iter:
    cmpq    %rbx, %rcx
    jae     .L2_store
    vmovsd  (%r10), %xmm1
    vmulsd  (%r15, %rcx, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    %rax, %r10
    incq    %rcx
    jmp     .L2_iter

.L2_store:
    vaddsd  (%r13, %rdi, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13, %rdi, 8)

    incq    %rdi
    jmp     .L2_outer

.L_done:
    vzeroupper

    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
