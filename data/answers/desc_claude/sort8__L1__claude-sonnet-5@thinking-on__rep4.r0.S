# sort8.S
# void sort8(long n, long *a)
#
# Sorts each consecutive group of 8 longs in a[] into ascending order.
# n is a positive multiple of 8.
#
# GNU assembler, AT&T syntax, x86-64 SysV ABI.

.macro CSWAP lo, hi
    movq \hi, %r15
    cmpq \hi, \lo
    cmovg \lo, \hi
    cmovg %r15, \lo
.endm

    .text
    .globl sort8
    .type sort8,@function
sort8:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %r14
    pushq   %r15

.Lloop:
    movq    0(%rsi),  %r8     # v0
    movq    8(%rsi),  %r9     # v1
    movq    16(%rsi), %r10    # v2
    movq    24(%rsi), %r11    # v3
    movq    32(%rsi), %rax    # v4
    movq    40(%rsi), %rcx    # v5
    movq    48(%rsi), %rdx    # v6
    movq    56(%rsi), %r14    # v7

    # Round 1: (0,1) (2,3) (4,5) (6,7)
    CSWAP   %r8,  %r9
    CSWAP   %r10, %r11
    CSWAP   %rax, %rcx
    CSWAP   %rdx, %r14

    # Round 2: (0,2) (1,3) (4,6) (5,7)
    CSWAP   %r8,  %r10
    CSWAP   %r9,  %r11
    CSWAP   %rax, %rdx
    CSWAP   %rcx, %r14

    # Round 3: (1,2) (5,6) (0,4) (3,7)
    CSWAP   %r9,  %r10
    CSWAP   %rcx, %rdx
    CSWAP   %r8,  %rax
    CSWAP   %r11, %r14

    # Round 4: (1,5) (2,6)
    CSWAP   %r9,  %rcx
    CSWAP   %r10, %rdx

    # Round 5: (1,4) (3,6)
    CSWAP   %r9,  %rax
    CSWAP   %r11, %rdx

    # Round 6: (2,4) (3,5)
    CSWAP   %r10, %rax
    CSWAP   %r11, %rcx

    # Round 7: (3,4)
    CSWAP   %r11, %rax

    movq    %r8,  0(%rsi)
    movq    %r9,  8(%rsi)
    movq    %r10, 16(%rsi)
    movq    %r11, 24(%rsi)
    movq    %rax, 32(%rsi)
    movq    %rcx, 40(%rsi)
    movq    %rdx, 48(%rsi)
    movq    %r14, 56(%rsi)

    addq    $64, %rsi
    subq    $8,  %rdi
    jg      .Lloop

    popq    %r15
    popq    %r14

.Ldone:
    ret

    .size sort8, .-sort8
