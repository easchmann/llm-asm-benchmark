    .globl gesummv
    .text
    .type gesummv, @function

gesummv:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      # n
    movsd   %xmm0, -56(%rsp)  # alpha
    movsd   %xmm1, -64(%rsp)  # beta
    movq    %rsi, %r13      # A
    movq    %rdx, %r14      # B
    movq    %rcx, %r15      # tmp
    movq    %r8, %rbx       # x
    movq    %r9, %r10       # y

    testq   %r12, %r12
    je      .Ldone

    xorl    %r11d, %r11d    # i = 0

.Li_loop:
    movq    %r11, %rcx
    imulq   %r12, %rcx      # rcx = i * n
    leaq    (%r13, %rcx, 8), %r8   # r8 = &A[i*n]
    leaq    (%r14, %rcx, 8), %r9   # r9 = &B[i*n]

    xorpd   %xmm0, %xmm0    # dotA = 0
    xorpd   %xmm1, %xmm1    # dotB = 0

    xorl    %eax, %eax      # j = 0

.Lj_loop:
    movsd   (%r8, %rax, 8), %xmm2
    movsd   (%rbx, %rax, 8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

    movsd   (%r9, %rax, 8), %xmm2
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

    incq    %rax
    cmpq    %r12, %rax
    jl      .Lj_loop

    movsd   %xmm0, (%r15, %r11, 8)

    movsd   -56(%rsp), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   -64(%rsp), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r10, %r11, 8)

    incq    %r11
    cmpq    %r12, %r11
    jl      .Li_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
