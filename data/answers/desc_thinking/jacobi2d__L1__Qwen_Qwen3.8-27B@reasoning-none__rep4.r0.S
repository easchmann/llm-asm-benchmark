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

    leaq    -2(%r12), %r13  # r13 = n - 2

    # Load 0.2 into xmm7
    # 0.2 as double = 0x3FC999999999999A
    # We'll use scalar double, so just need one 64-bit value
    movq    $0x3FC999999999999A, %r11
    # Use movd to load into low 64 bits of xmm7
    # But for scalar ops (mulsd), only the low 64 bits matter
    # movd loads low 64 bits, which is what we want for scalar
    movd    %r11, %xmm7      # xmm7 low 64 = 0.2

    .timestep_loop:
    # First sweep: B from A
    movq    $1, %rbx
    .sweep1_i:
    movq    $1, %rcx
    .sweep1_j:
    # &A[i][j]
    movq    %r12, %rax
    imulq   %rbx, %rax
    addq    %rcx, %rax
    leaq    (%r14, %rax, 8), %rax

    movsd   (%rax), %xmm0
    movsd   -8(%rax), %xmm1
    movsd   8(%rax), %xmm2

    movq    %r12, %r9
    salq    $3, %r9
    leaq    -%r9(%rax), %r10
    movsd   (%r10), %xmm3
    leaq    %r9(%rax), %r10
    movsd   (%r10), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm7, %xmm0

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

    # Second sweep: A from B
    movq    $1, %rbx
    .sweep2_i:
    movq    $1, %rcx
    .sweep2_j:
    movq    %r12, %rax
    imulq   %rbx, %rax
    addq    %rcx, %rax
    leaq    (%r15, %rax, 8), %rax

    movsd   (%rax), %xmm0
    movsd   -8(%rax), %xmm1
    movsd   8(%rax), %xmm2

    leaq    -%r9(%rax), %r10
    movsd   (%r10), %xmm3
    leaq    %r9(%rax), %r10
    movsd   (%r10), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm7, %xmm0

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
