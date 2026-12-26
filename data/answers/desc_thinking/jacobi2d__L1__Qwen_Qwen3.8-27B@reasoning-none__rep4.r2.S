    .section .text
    .globl jacobi2d
    .type   jacobi2d, @function

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    movq    %rsi, %r12      # r12 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = B

    # If n < 3, return
    cmpq    $3, %r12
    jl      .exit

    leaq    -2(%r12), %r13  # r13 = n - 2 (last interior index)

    # Load 0.2 into xmm7
    # 0.2 as double = 0x3FC999999999999A
    movq    $0x3FC999999999999A, %r11
    movd    %r11, %xmm7      # xmm7 low 64 bits = 0.2

    # row_stride = n * 8
    movq    %r12, %r9
    salq    $3, %r9             # r9 = n * 8

    .timestep_loop:
    # First sweep: B[i][j] from A
    movq    $1, %rbx
    .sweep1_i:
    movq    $1, %rcx
    .sweep1_j:
    # Compute &A[i][j]
    movq    %r12, %rax
    imulq   %rbx, %rax       # rax = i * n
    addq    %rcx, %rax       # rax = i * n + j
    leaq    (%r14, %rax, 8), %rax  # rax = &A[i][j]

    movsd   (%rax), %xmm0       # A[i][j]
    movsd   -8(%rax), %xmm1     # A[i][j-1]
    movsd   8(%rax), %xmm2      # A[i][j+1]

    # A[i+1][j] and A[i-1][j]
    # offset for one row = n * 8 bytes
    leaq    -%r9(%rax), %r10    # &A[i-1][j]
    movsd   (%r10), %xmm3

    leaq    %r9(%rax), %r10     # &A[i+1][j]
    movsd   (%r10), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm7, %xmm0

    # Write to B[i][j]
    movq    %r12, %rax
    imulq   %rbx, %rax
    addq    %rcx, %rax
    leaq    (%r15, %rax, 8), %rax
    movsd   %xmm0, (%rax)

    incq    %rcx
    cmpq    %r13, %rcx
    jle     .sweep1_j

    incq    %rbx
    cmpq    %r13, %rbx
    jle     .sweep1_i

    # Second sweep: A[i][j] from B
    movq    $1, %rbx
    .sweep2_i:
    movq    $1, %rcx
    .sweep2_j:
    # Compute &B[i][j]
    movq    %r12, %rax
    imulq   %rbx, %rax       # rax = i * n
    addq    %rcx, %rax       # rax = i * n + j
    leaq    (%r15, %rax, 8), %rax  # rax = &B[i][j]

    movsd   (%rax), %xmm0       # B[i][j]
    movsd   -8(%rax), %xmm1     # B[i][j-1]
    movsd   8(%rax), %xmm2      # B[i][j+1]

    # B[i+1][j] and B[i-1][j]
    leaq    -%r9(%rax), %r10    # &B[i-1][j]
    movsd   (%r10), %xmm3

    leaq    %r9(%rax), %r10     # &B[i+1][j]
    movsd   (%r10), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm7, %xmm0

    # Write to A[i][j]
    movq    %r12, %rax
    imulq   %rbx, %rax
    addq    %rcx, %rax
    leaq    (%r14, %rax, 8), %rax
    movsd   %xmm0, (%rax)

    incq    %rcx
    cmpq    %r13, %rcx
    jle     .sweep2_j

    incq    %rbx
    cmpq    %r13, %rbx
    jle     .sweep2_i

    decq    %rdi
    jne     .timestep_loop

.exit:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size jacobi2d, .-jacobi2d
