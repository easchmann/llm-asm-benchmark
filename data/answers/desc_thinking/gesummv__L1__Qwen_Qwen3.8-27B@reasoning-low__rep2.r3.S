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
    movsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm7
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

    vpxor   %xmm0, %xmm0, %xmm0   # accA = 0
    vpxor   %xmm1, %xmm1, %xmm1   # accB = 0

    # Main inner loop: 4 doubles per iteration
    cmpq    $4, %r11
    jl      .Lrem

.Linner4:
    vmovupd (%rax), %ymm2         # ymm2 = A[i][j..j+3]
    vmovupd (%rcx), %ymm3         # ymm3 = x[j..j+3]
    vmulpd  %ymm3, %ymm2, %ymm2   # ymm2 = A[i][j..j+3] * x[j..j+3]

    # Horizontal sum of ymm2 [a,b,c,d] -> scalar, add to accA
    vextractf128 $1, %ymm2, %xmm4  # xmm4 = [c, d]
    vaddpd     %xmm4, %xmm2, %xmm2  # xmm2 = [a+c, b+d]
    vpermilpd  $0x01, %xmm2, %xmm4  # xmm4 = [b+d, a+c]
    vaddsd     %xmm4, %xmm2, %xmm2  # xmm2[0] = a+b+c+d
    vaddsd     %xmm2, %xmm0, %xmm0  # accA += sum

    vmovupd (%rdx), %ymm2         # ymm2 = B[i][j..j+3]
    vmulpd  %ymm3, %ymm2, %ymm2   # ymm2 = B[i][j..j+3] * x[j..j+3]

    # Horizontal sum of ymm2 [a,b,c,d] -> scalar, add to accB
    vextractf128 $1, %ymm2, %xmm4  # xmm4 = [c, d]
    vaddpd     %xmm4, %xmm2, %xmm2  # xmm2 = [a+c, b+d]
    vpermilpd  $0x01, %xmm2, %xmm4  # xmm4 = [b+d, a+c]
    vaddsd     %xmm4, %xmm2, %xmm2  # xmm2[0] = a+b+c+d
    vaddsd     %xmm2, %xmm1, %xmm1  # accB += sum

    addq    $32, %rax
    addq    $32, %rcx
    addq    $32, %rdx
    subq    $4, %r11
    cmpq    $4, %r11
    jge     .Linner4

.Lrem:
    testq   %r11, %r11
    je      .Ldone

.Lscalar:
    vmovsd  (%rcx), %xmm2         # xmm2 = x[j]
    vmovsd  (%rax), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3   # A[i][j] * x[j]
    vaddsd  %xmm3, %xmm0, %xmm0   # accA += A[i][j]*x[j]

    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3   # B[i][j] * x[j]
    vaddsd  %xmm3, %xmm1, %xmm1   # accB += B[i][j]*x[j]

    addq    $8, %rax
    addq    $8, %rcx
    addq    $8, %rdx
    subq    $1, %r11
    testq   %r11, %r11
    jnz     .Lscalar

.Ldone:
    # xmm0 = dot(A[i], x), xmm1 = dot(B[i], x)
    movq    %r10, %rax
    salq    $3, %rax

    movsd   %xmm0, (%r14, %rax)   # tmp[i] = dot(A[i], x)

    vmulsd  %xmm6, %xmm0, %xmm2   # xmm2 = alpha * dot(A[i], x)
    vmulsd  %xmm7, %xmm1, %xmm1   # xmm1 = beta * dot(B[i], x)
    vaddsd  %xmm1, %xmm2, %xmm2   # xmm2 = alpha*dotA + beta*dotB

    movsd   %xmm2, (%rbp, %rax)   # y[i]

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
