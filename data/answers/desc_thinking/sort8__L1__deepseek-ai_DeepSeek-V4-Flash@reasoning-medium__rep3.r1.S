    .text
    .globl sort8
    .type sort8, @function

# sort8: void sort8(long n, long *a)
# Sorts each group of 8 consecutive 64-bit signed integers in ascending order.
# n is a positive multiple of 8.
sort8:
    # Save callee-saved registers we will clobber
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rcx = n / 8  (number of 8-element groups)
    movq    %rdi, %rcx
    shrq    $3, %rcx

.Lsort8_loop:
    testq   %rcx, %rcx
    jz      .Lsort8_done

    # Load the current 8-element group into r8..r15
    movq    0(%rsi), %r8
    movq    8(%rsi), %r9
    movq    16(%rsi), %r10
    movq    24(%rsi), %r11
    movq    32(%rsi), %r12
    movq    40(%rsi), %r13
    movq    48(%rsi), %r14
    movq    56(%rsi), %r15

    # ------------------------------------------------------------
    #  8-element sorting network (19 compare-exchanges)
    #  Each comparator is implemented with:
    #      mov tmp, first
    #      cmp first, second       # second - first
    #      cmovl second, first     # if second < first, first = second
    #      cmovl tmp, second       # if second < first, second = old first
    #  This yields ascending order (min in first, max in second).
    # ------------------------------------------------------------

    # Layer 1: (0,1), (2,3), (4,5), (6,7)
    movq    %r8, %rax
    cmpq    %r8, %r9
    cmovlq  %r9, %r8
    cmovlq  %rax, %r9

    movq    %r10, %rax
    cmpq    %r10, %r11
    cmovlq  %r11, %r10
    cmovlq  %rax, %r11

    movq    %r12, %rax
    cmpq    %r12, %r13
    cmovlq  %r13, %r12
    cmovlq  %rax, %r13

    movq    %r14, %rax
    cmpq    %r14, %r15
    cmovlq  %r15, %r14
    cmovlq  %rax, %r15

    # Layer 2: (0,2), (1,3), (4,6), (5,7)
    movq    %r8, %rax
    cmpq    %r8, %r10
    cmovlq  %r10, %r8
    cmovlq  %rax, %r10

    movq    %r9, %rax
    cmpq    %r9, %r11
    cmovlq  %r11, %r9
    cmovlq  %rax, %r11

    movq    %r12, %rax
    cmpq    %r12, %r14
    cmovlq  %r14, %r12
    cmovlq  %rax, %r14

    movq    %r13, %rax
    cmpq    %r13, %r15
    cmovlq  %r15, %r13
    cmovlq  %rax, %r15

    # Layer 3: (1,2), (5,6), (0,4), (3,7)
    movq    %r9, %rax
    cmpq    %r9, %r10
    cmovlq  %r10, %r9
    cmovlq  %rax, %r10

    movq    %r13, %rax
    cmpq    %r13, %r14
    cmovlq  %r14, %r13
    cmovlq  %rax, %r14

    movq    %r8, %rax
    cmpq    %r8, %r12
    cmovlq  %r12, %r8
    cmovlq  %rax, %r12

    movq    %r11, %rax
    cmpq    %r11, %r15
    cmovlq  %r15, %r11
    cmovlq  %rax, %r15

    # Layer 4: (1,5), (2,6), (1,4), (3,6)
    movq    %r9, %rax
    cmpq    %r9, %r13
    cmovlq  %r13, %r9
    cmovlq  %rax, %r13

    movq    %r10, %rax
    cmpq    %r10, %r14
    cmovlq  %r14, %r10
    cmovlq  %rax, %r14

    movq    %r9, %rax
    cmpq    %r9, %r12
    cmovlq  %r12, %r9
    cmovlq  %rax, %r12

    movq    %r11, %rax
    cmpq    %r11, %r14
    cmovlq  %r14, %r11
    cmovlq  %rax, %r14

    # Layer 5: (2,4), (3,5), (3,4)
    movq    %r10, %rax
    cmpq    %r10, %r12
    cmovlq  %r12, %r10
    cmovlq  %rax, %r12

    movq    %r11, %rax
    cmpq    %r11, %r13
    cmovlq  %r13, %r11
    cmovlq  %rax, %r13

    movq    %r11, %rax
    cmpq    %r11, %r12
    cmovlq  %r12, %r11
    cmovlq  %rax, %r12

    # Store the sorted group back
    movq    %r8, 0(%rsi)
    movq    %r9, 8(%rsi)
    movq    %r10, 16(%rsi)
    movq    %r11, 24(%rsi)
    movq    %r12, 32(%rsi)
    movq    %r13, 40(%rsi)
    movq    %r14, 48(%rsi)
    movq    %r15, 56(%rsi)

    # Advance to next group
    addq    $64, %rsi
    decq    %rcx
    jmp     .Lsort8_loop

.Lsort8_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret
.size sort8, .-sort8
