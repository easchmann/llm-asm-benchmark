    .text
    .globl syrk
    .type syrk, @function
syrk:
    # System V arguments:
    #   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta
    #   rdx = C, rcx = A

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              # r12 = n
    movq    %rsi, %r13              # r13 = m
    movq    %rdx, %r14              # r14 = C base
    movq    %rcx, %r15              # r15 = A base
    leaq    0(,%r13,8), %rbx        # rbx = size of an A row in bytes

    xorl    %r8d, %r8d              # i = 0
    movq    %r15, %r9               # r9 = &A[i][0]
    movq    %r14, %r10              # r10 = &C[i][0]

.Louter_loop:
    xorl    %r11d, %r11d            # j = 0
    movq    %r15, %rax              # rax = &A[j][0], initially j = 0

.Linner_loop:
    xorpd   %xmm2, %xmm2            # dot product = 0.0
    movq    %r9, %rsi               # rsi = current element of A[i]
    movq    %rax, %rdx              # rdx = current element of A[j]
    movq    %r13, %rcx              # rcx = k countdown

.Ldot_loop:
    movsd   (%rsi), %xmm3
    mulsd   (%rdx), %xmm3
    addsd   %xmm3, %xmm2

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Ldot_loop

    mulsd   %xmm0, %xmm2            # alpha * dot product
    movsd   (%r10,%r11,8), %xmm3
    mulsd   %xmm1, %xmm3            # beta * C[i][j]
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r10,%r11,8)

    addq    %rbx, %rax              # advance to A[j+1]
    incq    %r11                    # ++j
    cmpq    %r8, %r11
    jle     .Linner_loop            # continue while j <= i

    addq    %rbx, %r9               # advance to A[i+1]
    leaq    (%r10,%r12,8), %r10     # advance to C[i+1]
    incq    %r8                     # ++i
    cmpq    %r12, %r8
    jl      .Louter_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
