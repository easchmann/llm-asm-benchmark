    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    # %rdi=n, %xmm0=alpha, %xmm1=beta, %rsi=A, %rdx=B, %rcx=tmp, %r8=x, %r9=y
    movq    %rdi, %rbx
    movsd   %xmm0, %xmm2
    movsd   %xmm1, %xmm3
    movq    %rsi, %r12
    movq    %rdx, %r13
    movq    %rcx, %r14
    movq    %r8,  %r15
    movq    %r9,  %rbp

    xorl    %r10d, %r10d          # i = 0

.Louter:
    # Compute A row pointer: &A[i*n]
    movq    %rbx, %rax
    imulq   %r10, %rax
    salq    $3, %rax
    addq    %r12, %rax            # rax = &A[i][0]

    # Compute B row pointer: &B[i*n]
    movq    %rbx, %rdx
    imulq   %r10, %rdx
    salq    $3, %rdx
    addq    %r13, %rdx            # rdx = &B[i][0]

    movq    %r15, %rcx            # rcx = &x[0]
    movq    %rbx, %r11            # r11 = n (inner loop remaining)

    vpxorq  %ymm4, %ymm4          # accA = 0
    vpxorq  %ymm5, %ymm5          # accB = 0

    # Main inner loop: 4 doubles per iteration
    cmpq    $4, %r11
    jl      .Lrem

.Linner4:
    vmovupd %ymm0, (%rax)         # ymm0 = A[i][j..j+3]
    vmovupd %ymm1, (%rcx)         # ymm1 = x[j..j+3]
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4

    vmovupd %ymm0, (%rdx)         # ymm0 = B[i][j..j+3]
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm5, %ymm5

    addq    $32, %rax
    addq    $32, %rcx
    addq    $32, %rdx
    subq    $4, %r11
    cmpq    $4, %r11
    jge     .Linner4

.Lrem:
    testq   %r11, %r11
    je      .Lreduce

.Lscalar:
    vmovsd  (%rcx), %xmm0         # xmm0 = x[j]
    vmovsd  (%rax), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1   # A[i][j] * x[j]
    vaddsd  %xmm1, %xmm4, %xmm4

    vmovsd  (%rdx), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1   # B[i][j] * x[j]
    vaddsd  %xmm1, %xmm5, %xmm5

    addq    $8, %rax
    addq    $8, %rcx
    addq    $8, %rdx
    subq    $1, %r11
    testq   %r11, %r11
    jnz     .Lscalar

.Lreduce:
    # Horizontal sum of ymm4 -> xmm4 (dot product of A row and x)
    vpermilpd $0x01, %ymm4, %ymm0
    vaddpd    %ymm0, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm0
    vaddsd    %xmm0, %xmm4, %xmm4

    # Horizontal sum of ymm5 -> xmm5 (dot product of B row and x)
    vpermilpd $0x01, %ymm5, %ymm0
    vaddpd    %ymm0, %ymm5, %ymm5
    vextractf128 $1, %ymm5, %xmm0
    vaddsd    %xmm0, %xmm5, %xmm5

    # Store tmp[i] = dot(A[i], x)
    movq    %r10, %rax
    salq    $3, %rax
    movsd   %xmm4, (%r14, %rax)

    # y[i] = alpha * tmp[i] + beta * dot(B[i], x)
    vmulsd  %xmm2, %xmm4, %xmm1
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1

    movsd   %xmm1, (%rbp, %rax)

    # Next row
    incq    %r10
    cmpq    %rbx, %r10
    jl      .Louter

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
