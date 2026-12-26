    .text
    .globl sort8
    .type sort8,@function

    # Compare-and-swap macro: ensures a <= b (signed 64-bit),
    # using %rax as scratch register.
    .macro CMPSWAP a, b
        movq \a, %rax
        cmpq \b, \a
        cmovg \b, \a
        cmovg %rax, \b
    .endm

sort8:
    # rdi = n, rsi = a
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

.Lgroup:
    movq    (%rsi),   %r8
    movq    8(%rsi),  %r9
    movq    16(%rsi), %r10
    movq    24(%rsi), %r11
    movq    32(%rsi), %r12
    movq    40(%rsi), %r13
    movq    48(%rsi), %r14
    movq    56(%rsi), %r15

    CMPSWAP %r8,  %r9    # {0,1}
    CMPSWAP %r10, %r11   # {2,3}
    CMPSWAP %r12, %r13   # {4,5}
    CMPSWAP %r14, %r15   # {6,7}
    CMPSWAP %r8,  %r10   # {0,2}
    CMPSWAP %r9,  %r11   # {1,3}
    CMPSWAP %r12, %r14   # {4,6}
    CMPSWAP %r13, %r15   # {5,7}
    CMPSWAP %r9,  %r10   # {1,2}
    CMPSWAP %r13, %r14   # {5,6}
    CMPSWAP %r8,  %r12   # {0,4}
    CMPSWAP %r11, %r15   # {3,7}
    CMPSWAP %r9,  %r13   # {1,5}
    CMPSWAP %r10, %r14   # {2,6}
    CMPSWAP %r9,  %r12   # {1,4}
    CMPSWAP %r11, %r14   # {3,6}
    CMPSWAP %r10, %r12   # {2,4}
    CMPSWAP %r11, %r13   # {3,5}
    CMPSWAP %r11, %r12   # {3,4}

    movq    %r8,  (%rsi)
    movq    %r9,  8(%rsi)
    movq    %r10, 16(%rsi)
    movq    %r11, 24(%rsi)
    movq    %r12, 32(%rsi)
    movq    %r13, 40(%rsi)
    movq    %r14, 48(%rsi)
    movq    %r15, 56(%rsi)

    addq    $64, %rsi
    subq    $8, %rdi
    jg      .Lgroup

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12

.Ldone:
    ret

    .size sort8, .-sort8
