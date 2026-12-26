# void sort8(long n, long *a)
# Sort each consecutive group of 8 longs into ascending order, in place.
#
# Approach: for each group of 8 elements, perform a sorting network
# using scalar compare-and-swap operations via cmovg/cmovl on registers.
#
# Sorting network for 8 elements (Batcher's odd-even mergesort), 19 comparators:
# (0,1)(2,3)(4,5)(6,7)
# (0,2)(1,3)(4,6)(5,7)
# (1,2)(5,6)
# (0,4)(1,5)(2,6)(3,7)
# (2,4)(3,5)
# (1,2)(3,4)(5,6)
#
# We load the 8 elements into registers, apply compare-exchange for
# each comparator pair, then store back.

.globl sort8
.text
.type sort8,@function
sort8:
    # rdi = n, rsi = a
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %rax, %rax        # rax = index of group start (in elements)
.Lgroup_loop:
    cmpq    %rdi, %rax
    jge     .Ldone

    # compute pointer to current group: rsi + rax*8
    movq    %rax, %r11
    shlq    $3, %r11
    leaq    (%rsi, %r11), %r10   # r10 = base pointer for this group of 8

    movq    0(%r10), %r8
    movq    8(%r10), %r9
    movq    16(%r10), %rcx
    movq    24(%r10), %rdx
    movq    32(%r10), %rbx
    movq    40(%r10), %rbp
    movq    48(%r10), %r12
    movq    56(%r10), %r13
    # r8..r9..rcx..rdx..rbx..rbp..r12..r13 = elements 0..7

    # macro-like compare-swap using a temp register r14/r15
    # (0,1): r8,r9
    movq    %r8, %r14
    cmpq    %r9, %r8
    cmovg   %r9, %r8
    cmovg   %r14, %r9

    # (2,3): rcx,rdx
    movq    %rcx, %r14
    cmpq    %rdx, %rcx
    cmovg   %rdx, %rcx
    cmovg   %r14, %rdx

    # (4,5): rbx,rbp
    movq    %rbx, %r14
    cmpq    %rbp, %rbx
    cmovg   %rbp, %rbx
    cmovg   %r14, %rbp

    # (6,7): r12,r13
    movq    %r12, %r14
    cmpq    %r13, %r12
    cmovg   %r13, %r12
    cmovg   %r14, %r13

    # (0,2): r8,rcx
    movq    %r8, %r14
    cmpq    %rcx, %r8
    cmovg   %rcx, %r8
    cmovg   %r14, %rcx

    # (1,3): r9,rdx
    movq    %r9, %r14
    cmpq    %rdx, %r9
    cmovg   %rdx, %r9
    cmovg   %r14, %rdx

    # (4,6): rbx,r12
    movq    %rbx, %r14
    cmpq    %r12, %rbx
    cmovg   %r12, %rbx
    cmovg   %r14, %r12

    # (5,7): rbp,r13
    movq    %rbp, %r14
    cmpq    %r13, %rbp
    cmovg   %r13, %rbp
    cmovg   %r14, %r13

    # (1,2): r9,rcx
    movq    %r9, %r14
    cmpq    %rcx, %r9
    cmovg   %rcx, %r9
    cmovg   %r14, %rcx

    # (5,6): rbp,r12
    movq    %rbp, %r14
    cmpq    %r12, %rbp
    cmovg   %r12, %rbp
    cmovg   %r14, %r12

    # (0,4): r8,rbx
    movq    %r8, %r14
    cmpq    %rbx, %r8
    cmovg   %rbx, %r8
    cmovg   %r14, %rbx

    # (1,5): r9,rbp
    movq    %r9, %r14
    cmpq    %rbp, %r9
    cmovg   %rbp, %r9
    cmovg   %r14, %rbp

    # (2,6): rcx,r12
    movq    %rcx, %r14
    cmpq    %r12, %rcx
    cmovg   %r12, %rcx
    cmovg   %r14, %r12

    # (3,7): rdx,r13
    movq    %rdx, %r14
    cmpq    %r13, %rdx
    cmovg   %r13, %rdx
    cmovg   %r14, %r13

    # (2,4): rcx,rbx
    movq    %rcx, %r14
    cmpq    %rbx, %rcx
    cmovg   %rbx, %rcx
    cmovg   %r14, %rbx

    # (3,5): rdx,rbp
    movq    %rdx, %r14
    cmpq    %rbp, %rdx
    cmovg   %rbp, %rdx
    cmovg   %r14, %rbp

    # (1,2): r9,rcx
    movq    %r9, %r14
    cmpq    %rcx, %r9
    cmovg   %rcx, %r9
    cmovg   %r14, %rcx

    # (3,4): rdx,rbx
    movq    %rdx, %r14
    cmpq    %rbx, %rdx
    cmovg   %rbx, %rdx
    cmovg   %r14, %rbx

    # (5,6): rbp,r12
    movq    %rbp, %r14
    cmpq    %r12, %rbp
    cmovg   %r12, %rbp
    cmovg   %r14, %r12

    # store back in order: r8,r9,rcx,rdx,rbx,rbp,r12,r13
    movq    %r8, 0(%r10)
    movq    %r9, 8(%r10)
    movq    %rcx, 16(%r10)
    movq    %rdx, 24(%r10)
    movq    %rbx, 32(%r10)
    movq    %rbp, 40(%r10)
    movq    %r12, 48(%r10)
    movq    %r13, 56(%r10)

    addq    $8, %rax
    jmp     .Lgroup_loop

.Ldone:
    ret
    .size sort8, .-sort8
