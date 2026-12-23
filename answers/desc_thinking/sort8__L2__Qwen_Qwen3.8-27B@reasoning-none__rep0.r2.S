    .section .text
    .globl sort8
    .type sort8, @function

# sort8(long n, long *a)
# Sorts each group of 8 consecutive 64-bit integers in-place.
# Uses all-pairs compare-exchange (28 comparisons) for correctness.

# Register assignment:
# r10 = pos 0
# r11 = pos 1
# r12 = pos 2
# r13 = pos 3
# r14 = pos 4
# r15 = pos 5
# rbx = pos 6
# rcx = pos 7
# rax = temp
# r8  = number of groups
# r9  = pointer to current group

sort8:
    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n, rsi = a
    movq    %rsi, %r9        # r9 = a
    movq    %rdi, %r8        # r8 = n
    shrq    $3, %r8          # r8 = n/8 = number of groups

    # Loop over each group
    testq   %r8, %r8
    jz      .done

.group_loop:
    # Load 8 longs into registers
    movq    0(%r9), %r10
    movq    8(%r9), %r11
    movq    16(%r9), %r12
    movq    24(%r9), %r13
    movq    32(%r9), %r14
    movq    40(%r9), %r15
    movq    48(%r9), %rbx
    movq    56(%r9), %rcx

    # Compare-exchange (i,j): ensure pos_i <= pos_j
    # Pattern: cmpq src, dst; movq dst, rax; cmovg src, dst; cmovg rax, src

    # (0,1): r10, r11
    cmpq    %r11, %r10
    movq    %r10, %rax
    cmovg   %r11, %r10
    cmovg   %rax, %r11

    # (0,2): r10, r12
    cmpq    %r12, %r10
    movq    %r10, %rax
    cmovg   %r12, %r10
    cmovg   %rax, %r12

    # (0,3): r10, r13
    cmpq    %r13, %r10
    movq    %r10, %rax
    cmovg   %r13, %r10
    cmovg   %rax, %r13

    # (0,4): r10, r14
    cmpq    %r14, %r10
    movq    %r10, %rax
    cmovg   %r14, %r10
    cmovg   %rax, %r14

    # (0,5): r10, r15
    cmpq    %r15, %r10
    movq    %r10, %rax
    cmovg   %r15, %r10
    cmovg   %rax, %r15

    # (0,6): r10, rbx
    cmpq    %rbx, %r10
    movq    %r10, %rax
    cmovg   %rbx, %r10
    cmovg   %rax, %rbx

    # (0,7): r10, rcx
    cmpq    %rcx, %r10
    movq    %r10, %rax
    cmovg   %rcx, %r10
    cmovg   %rax, %rcx

    # (1,2): r11, r12
    cmpq    %r12, %r11
    movq    %r11, %rax
    cmovg   %r12, %r11
    cmovg   %rax, %r12

    # (1,3): r11, r13
    cmpq    %r13, %r11
    movq    %r11, %rax
    cmovg   %r13, %r11
    cmovg   %rax, %r13

    # (1,4): r11, r14
    cmpq    %r14, %r11
    movq    %r11, %rax
    cmovg   %r14, %r11
    cmovg   %rax, %r14

    # (1,5): r11, r15
    cmpq    %r15, %r11
    movq    %r11, %rax
    cmovg   %r15, %r11
    cmovg   %rax, %r15

    # (1,6): r11, rbx
    cmpq    %rbx, %r11
    movq    %r11, %rax
    cmovg   %rbx, %r11
    cmovg   %rax, %rbx

    # (1,7): r11, rcx
    cmpq    %rcx, %r11
    movq    %r11, %rax
    cmovg   %rcx, %r11
    cmovg   %rax, %rcx

    # (2,3): r12, r13
    cmpq    %r13, %r12
    movq    %r12, %rax
    cmovg   %r13, %r12
    cmovg   %rax, %r13

    # (2,4): r12, r14
    cmpq    %r14, %r12
    movq    %r12, %rax
    cmovg   %r14, %r12
    cmovg   %rax, %r14

    # (2,5): r12, r15
    cmpq    %r15, %r12
    movq    %r12, %rax
    cmovg   %r15, %r12
    cmovg   %rax, %r15

    # (2,6): r12, rbx
    cmpq    %rbx, %r12
    movq    %r12, %rax
    cmovg   %rbx, %r12
    cmovg   %rax, %rbx

    # (2,7): r12, rcx
    cmpq    %rcx, %r12
    movq    %r12, %rax
    cmovg   %rcx, %r12
    cmovg   %rax, %rcx

    # (3,4): r13, r14
    cmpq    %r14, %r13
    movq    %r13, %rax
    cmovg   %r14, %r13
    cmovg   %rax, %r14

    # (3,5): r13, r15
    cmpq    %r15, %r13
    movq    %r13, %rax
    cmovg   %r15, %r13
    cmovg   %rax, %r15

    # (3,6): r13, rbx
    cmpq    %rbx, %r13
    movq    %r13, %rax
    cmovg   %rbx, %r13
    cmovg   %rax, %rbx

    # (3,7): r13, rcx
    cmpq    %rcx, %r13
    movq    %r13, %rax
    cmovg   %rcx, %r13
    cmovg   %rax, %rcx

    # (4,5): r14, r15
    cmpq    %r15, %r14
    movq    %r14, %rax
    cmovg   %r15, %r14
    cmovg   %rax, %r15

    # (4,6): r14, rbx
    cmpq    %rbx, %r14
    movq    %r14, %rax
    cmovg   %rbx, %r14
    cmovg   %rax, %rbx

    # (4,7): r14, rcx
    cmpq    %rcx, %r14
    movq    %r14, %rax
    cmovg   %rcx, %r14
    cmovg   %rax, %rcx

    # (5,6): r15, rbx
    cmpq    %rbx, %r15
    movq    %r15, %rax
    cmovg   %rbx, %r15
    cmovg   %rax, %rbx

    # (5,7): r15, rcx
    cmpq    %rcx, %r15
    movq    %r15, %rax
    cmovg   %rcx, %r15
    cmovg   %rax, %rcx

    # (6,7): rbx, rcx
    cmpq    %rcx, %rbx
    movq    %rbx, %rax
    cmovg   %rcx, %rbx
    cmovg   %rax, %rcx

    # Store back
    movq    %r10, 0(%r9)
    movq    %r11, 8(%r9)
    movq    %r12, 16(%r9)
    movq    %r13, 24(%r9)
    movq    %r14, 32(%r9)
    movq    %r15, 40(%r9)
    movq    %rbx, 48(%r9)
    movq    %rcx, 56(%r9)

    # Advance
    addq    $64, %r9
    decq    %r8
    jnz     .group_loop

.done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size sort8, .-sort8
