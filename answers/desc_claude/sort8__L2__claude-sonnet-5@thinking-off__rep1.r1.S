# sort8.S
# void sort8(long n, long *a)
# Sorts each consecutive group of 8 longs in ascending order.
#
# Uses a 19-comparator sorting network for 8 elements.

.globl sort8
.text
.type sort8,@function

sort8:
    # rdi = n, rsi = a
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %r8           # r8 = pointer to current group
    movq    %rdi, %r9           # r9 = n (remaining count)

.Lloop:
    movq    0(%r8), %r10        # v0
    movq    8(%r8), %r11        # v1
    movq    16(%r8), %r12       # v2
    movq    24(%r8), %r13       # v3
    movq    32(%r8), %r14       # v4
    movq    40(%r8), %r15       # v5
    movq    48(%r8), %rax       # v6
    movq    56(%r8), %rbx       # v7

    # (v0,v1)
    cmpq    %r11, %r10
    movq    %r10, %rdx
    cmovg   %r11, %r10
    cmovg   %rdx, %r11

    # (v2,v3)
    cmpq    %r13, %r12
    movq    %r12, %rdx
    cmovg   %r13, %r12
    cmovg   %rdx, %r13

    # (v4,v5)
    cmpq    %r15, %r14
    movq    %r14, %rdx
    cmovg   %r15, %r14
    cmovg   %rdx, %r15

    # (v6,v7)
    cmpq    %rbx, %rax
    movq    %rax, %rdx
    cmovg   %rbx, %rax
    cmovg   %rdx, %rbx

    # (v0,v2)
    cmpq    %r12, %r10
    movq    %r10, %rdx
    cmovg   %r12, %r10
    cmovg   %rdx, %r12

    # (v1,v3)
    cmpq    %r13, %r11
    movq    %r11, %rdx
    cmovg   %r13, %r11
    cmovg   %rdx, %r13

    # (v4,v6)
    cmpq    %rax, %r14
    movq    %r14, %rdx
    cmovg   %rax, %r14
    cmovg   %rdx, %rax

    # (v5,v7)
    cmpq    %rbx, %r15
    movq    %r15, %rdx
    cmovg   %rbx, %r15
    cmovg   %rdx, %rbx

    # (v1,v2)
    cmpq    %r12, %r11
    movq    %r11, %rdx
    cmovg   %r12, %r11
    cmovg   %rdx, %r12

    # (v5,v6)
    cmpq    %rax, %r15
    movq    %r15, %rdx
    cmovg   %rax, %r15
    cmovg   %rdx, %rax

    # (v0,v4)
    cmpq    %r14, %r10
    movq    %r10, %rdx
    cmovg   %r14, %r10
    cmovg   %rdx, %r14

    # (v3,v7)
    cmpq    %rbx, %r13
    movq    %r13, %rdx
    cmovg   %rbx, %r13
    cmovg   %rdx, %rbx

    # (v1,v5)
    cmpq    %r15, %r11
    movq    %r11, %rdx
    cmovg   %r15, %r11
    cmovg   %rdx, %r15

    # (v2,v6)
    cmpq    %rax, %r12
    movq    %r12, %rdx
    cmovg   %rax, %r12
    cmovg   %rdx, %rax

    # (v1,v4)
    cmpq    %r14, %r11
    movq    %r11, %rdx
    cmovg   %r14, %r11
    cmovg   %rdx, %r14

    # (v3,v6)
    cmpq    %rax, %r13
    movq    %r13, %rdx
    cmovg   %rax, %r13
    cmovg   %rdx, %rax

    # (v2,v4)
    cmpq    %r14, %r12
    movq    %r12, %rdx
    cmovg   %r14, %r12
    cmovg   %rdx, %r14

    # (v3,v5)
    cmpq    %r15, %r13
    movq    %r13, %rdx
    cmovg   %r15, %r13
    cmovg   %rdx, %r15

    # (v3,v4)
    cmpq    %r14, %r13
    movq    %r13, %rdx
    cmovg   %r14, %r13
    cmovg   %rdx, %r14

    # Store results back
    movq    %r10, 0(%r8)
    movq    %r11, 8(%r8)
    movq    %r12, 16(%r8)
    movq    %r13, 24(%r8)
    movq    %r14, 32(%r8)
    movq    %r15, 40(%r8)
    movq    %rax, 48(%r8)
    movq    %rbx, 56(%r8)

    addq    $64, %r8
    subq    $8, %r9
    cmpq    $8, %r9
    jge     .Lloop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

.Ldone:
    ret

.size sort8, .-sort8
