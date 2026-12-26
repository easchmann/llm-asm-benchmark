    .text
    .globl sort8
    .type sort8, @function

    # Compare-and-swap: if ra > rb, swap them (ra <- min, rb <- max)
    .macro CSWAP ra, rb
    movq    \ra, %rax
    cmpq    \rb, \ra
    cmovg   \rb, \ra
    cmovg   %rax, \rb
    .endm

sort8:
    # %rdi = n, %rsi = a
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rcx       # rcx = remaining count
    movq    %rsi, %rdx       # rdx = current group pointer

.Lloop:
    testq   %rcx, %rcx
    jle     .Ldone

    movq    0(%rdx), %r8
    movq    8(%rdx), %r9
    movq    16(%rdx), %r10
    movq    24(%rdx), %r11
    movq    32(%rdx), %r12
    movq    40(%rdx), %r13
    movq    48(%rdx), %r14
    movq    56(%rdx), %r15

    # 8-element optimal sorting network (19 comparators)
    CSWAP   %r8, %r9
    CSWAP   %r10, %r11
    CSWAP   %r12, %r13
    CSWAP   %r14, %r15

    CSWAP   %r8, %r10
    CSWAP   %r9, %r11
    CSWAP   %r12, %r14
    CSWAP   %r13, %r15

    CSWAP   %r9, %r10
    CSWAP   %r13, %r14
    CSWAP   %r8, %r12
    CSWAP   %r11, %r15

    CSWAP   %r9, %r13
    CSWAP   %r10, %r14

    CSWAP   %r9, %r12
    CSWAP   %r11, %r14

    CSWAP   %r10, %r12
    CSWAP   %r11, %r13

    CSWAP   %r11, %r12

    movq    %r8, 0(%rdx)
    movq    %r9, 8(%rdx)
    movq    %r10, 16(%rdx)
    movq    %r11, 24(%rdx)
    movq    %r12, 32(%rdx)
    movq    %r13, 40(%rdx)
    movq    %r14, 48(%rdx)
    movq    %r15, 56(%rdx)

    addq    $64, %rdx
    subq    $8, %rcx
    jmp     .Lloop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size sort8, .-sort8
