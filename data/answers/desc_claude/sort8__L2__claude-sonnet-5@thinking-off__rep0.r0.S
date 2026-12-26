# sort8.S
# void sort8(long n, long *a)
# Sorts each consecutive group of 8 longs in-place, ascending.
# n is a positive multiple of 8.
#
# AT&T syntax, x86-64 SysV ABI, GAS.

    .text
    .globl sort8
    .type sort8, @function

sort8:
    # rdi = n, rsi = a
    # number of groups = n / 8
    movq    %rdi, %rax
    sarq    $3, %rax          # rax = n/8  (n is multiple of 8, non-negative)
    testq   %rax, %rax
    jle     .Ldone

    movq    %rsi, %r15        # r15 = current group pointer
    movq    %rax, %r14        # r14 = loop counter (number of groups)

.Lgroup_loop:
    # Load 8 elements into r8..r15? We need r15 for pointer, so use other regs.
    # Use: rax, rbx, rcx, rdx, r8, r9, r10, r11 for the 8 values.
    movq    (%r15), %rax      # a0
    movq    8(%r15), %rbx     # a1
    movq    16(%r15), %rcx    # a2
    movq    24(%r15), %rdx    # a3
    movq    32(%r15), %r8     # a4
    movq    40(%r15), %r9     # a5
    movq    48(%r15), %r10    # a6
    movq    56(%r15), %r11    # a7

    # Optimal 8-element sorting network (Batcher), 19 compare-swap ops.
    # Each CSWAP(x,y): if x > y then swap(x,y)  -> ensures x <= y.
    # Pairs (0-indexed): rax,rbx,rcx,rdx,r8,r9,r10,r11 = a0..a7

    # Round 1
    # (0,1)(2,3)(4,5)(6,7)
    movq    %rax, %r12
    cmpq    %rbx, %rax
    cmovgq  %rbx, %rax
    cmovgq  %r12, %rbx

    movq    %rcx, %r12
    cmpq    %rdx, %rcx
    cmovgq  %rdx, %rcx
    cmovgq  %r12, %rdx

    movq    %r8, %r12
    cmpq    %r9, %r8
    cmovgq  %r9, %r8
    cmovgq  %r12, %r9

    movq    %r10, %r12
    cmpq    %r11, %r10
    cmovgq  %r11, %r10
    cmovgq  %r12, %r11

    # Round 2
    # (0,2)(1,3)(4,6)(5,7)
    movq    %rax, %r12
    cmpq    %rcx, %rax
    cmovgq  %rcx, %rax
    cmovgq  %r12, %rcx

    movq    %rbx, %r12
    cmpq    %rdx, %rbx
    cmovgq  %rdx, %rbx
    cmovgq  %r12, %rdx

    movq    %r8, %r12
    cmpq    %r10, %r8
    cmovgq  %r10, %r8
    cmovgq  %r12, %r10

    movq    %r9, %r12
    cmpq    %r11, %r9
    cmovgq  %r11, %r9
    cmovgq  %r12, %r11

    # Round 3
    # (1,2)(5,6)(0,4)(3,7)
    movq    %rbx, %r12
    cmpq    %rcx, %rbx
    cmovgq  %rcx, %rbx
    cmovgq  %r12, %rcx

    movq    %r9, %r12
    cmpq    %r10, %r9
    cmovgq  %r10, %r9
    cmovgq  %r12, %r10

    movq    %rax, %r12
    cmpq    %r8, %rax
    cmovgq  %r8, %rax
    cmovgq  %r12, %r8

    movq    %rdx, %r12
    cmpq    %r11, %rdx
    cmovgq  %r11, %rdx
    cmovgq  %r12, %r11

    # Round 4
    # (1,5)(2,6)
    movq    %rbx, %r12
    cmpq    %r9, %rbx
    cmovgq  %r9, %rbx
    cmovgq  %r12, %r9

    movq    %rcx, %r12
    cmpq    %r10, %rcx
    cmovgq  %r10, %rcx
    cmovgq  %r12, %r10

    # Round 5
    # (1,4)(3,6)
    movq    %rbx, %r12
    cmpq    %r8, %rbx
    cmovgq  %r8, %rbx
    cmovgq  %r12, %r8

    movq    %rdx, %r12
    cmpq    %r10, %rdx
    cmovgq  %r10, %rdx
    cmovgq  %r12, %r10

    # Round 6
    # (2,4)(3,5)
    movq    %rcx, %r12
    cmpq    %r8, %rcx
    cmovgq  %r8, %rcx
    cmovgq  %r12, %r8

    movq    %rdx, %r12
    cmpq    %r9, %rdx
    cmovgq  %r9, %rdx
    cmovgq  %r12, %r9

    # Round 7
    # (3,4)
    movq    %rdx, %r12
    cmpq    %r8, %rdx
    cmovgq  %r8, %rdx
    cmovgq  %r12, %r8

    # Store results back
    movq    %rax, (%r15)
    movq    %rbx, 8(%r15)
    movq    %rcx, 16(%r15)
    movq    %rdx, 24(%r15)
    movq    %r8, 32(%r15)
    movq    %r9, 40(%r15)
    movq    %r10, 48(%r15)
    movq    %r11, 56(%r15)

    addq    $64, %r15
    decq    %r14
    jnz     .Lgroup_loop

.Ldone:
    ret

    .size sort8, .-sort8
