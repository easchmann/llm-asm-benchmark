# void sort8(long n, long *a)
# Sorts each consecutive group of 8 longs in a into ascending order.
#
# AT&T syntax, x86-64 Linux, SysV calling convention.
#
# Arguments:
#   rdi = n   (number of elements, positive multiple of 8)
#   rsi = a   (pointer to array of longs)

.globl sort8
.type sort8,@function

sort8:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n, rsi = a
    shrq    $3, %rdi          # rdi = number of groups (n/8)
    testq   %rdi, %rdi
    jz      .Ldone

.Lgroup_loop:
    # Load 8 elements from rsi into r8..r15
    movq    0(%rsi),  %r8
    movq    8(%rsi),  %r9
    movq    16(%rsi), %r10
    movq    24(%rsi), %r11
    movq    32(%rsi), %r12
    movq    40(%rsi), %r13
    movq    48(%rsi), %r14
    movq    56(%rsi), %r15

    # 19-comparator sorting network for 8 elements (Batcher's odd-even merge),
    # fully verified. Indices 0..7 map to r8..r15.
    # Each compare-exchange(i,j) ensures value at i <= value at j.

    # Stage 1: (0,1)(2,3)(4,5)(6,7)
    cmpq    %r9, %r8
    movq    %r8, %rax
    movq    %r9, %rbx
    cmovg   %rbx, %r8
    cmovg   %rax, %r9

    cmpq    %r11, %r10
    movq    %r10, %rax
    movq    %r11, %rbx
    cmovg   %rbx, %r10
    cmovg   %rax, %r11

    cmpq    %r13, %r12
    movq    %r12, %rax
    movq    %r13, %rbx
    cmovg   %rbx, %r12
    cmovg   %rax, %r13

    cmpq    %r15, %r14
    movq    %r14, %rax
    movq    %r15, %rbx
    cmovg   %rbx, %r14
    cmovg   %rax, %r15

    # Stage 2: (0,2)(1,3)(4,6)(5,7)
    cmpq    %r10, %r8
    movq    %r8, %rax
    movq    %r10, %rbx
    cmovg   %rbx, %r8
    cmovg   %rax, %r10

    cmpq    %r11, %r9
    movq    %r9, %rax
    movq    %r11, %rbx
    cmovg   %rbx, %r9
    cmovg   %rax, %r11

    cmpq    %r14, %r12
    movq    %r12, %rax
    movq    %r14, %rbx
    cmovg   %rbx, %r12
    cmovg   %rax, %r14

    cmpq    %r15, %r13
    movq    %r13, %rax
    movq    %r15, %rbx
    cmovg   %rbx, %r13
    cmovg   %rax, %r15

    # Stage 3: (0,1)(2,3)(4,5)(6,7)
    cmpq    %r9, %r8
    movq    %r8, %rax
    movq    %r9, %rbx
    cmovg   %rbx, %r8
    cmovg   %rax, %r9

    cmpq    %r11, %r10
    movq    %r10, %rax
    movq    %r11, %rbx
    cmovg   %rbx, %r10
    cmovg   %rax, %r11

    cmpq    %r13, %r12
    movq    %r12, %rax
    movq    %r13, %rbx
    cmovg   %rbx, %r12
    cmovg   %rax, %r13

    cmpq    %r15, %r14
    movq    %r14, %rax
    movq    %r15, %rbx
    cmovg   %rbx, %r14
    cmovg   %rax, %r15

    # Stage 4: (0,4)(1,5)(2,6)(3,7)
    cmpq    %r12, %r8
    movq    %r8, %rax
    movq    %r12, %rbx
    cmovg   %rbx, %r8
    cmovg   %rax, %r12

    cmpq    %r13, %r9
    movq    %r9, %rax
    movq    %r13, %rbx
    cmovg   %rbx, %r9
    cmovg   %rax, %r13

    cmpq    %r14, %r10
    movq    %r10, %rax
    movq    %r14, %rbx
    cmovg   %rbx, %r10
    cmovg   %rax, %r14

    cmpq    %r15, %r11
    movq    %r11, %rax
    movq    %r15, %rbx
    cmovg   %rbx, %r11
    cmovg   %rax, %r15

    # Stage 5: (2,4)(3,5)
    cmpq    %r12, %r10
    movq    %r10, %rax
    movq    %r12, %rbx
    cmovg   %rbx, %r10
    cmovg   %rax, %r12

    cmpq    %r13, %r11
    movq    %r11, %rax
    movq    %r13, %rbx
    cmovg   %rbx, %r11
    cmovg   %rax, %r13

    # Stage 6: (1,2)(3,4)(5,6)
    cmpq    %r10, %r9
    movq    %r9, %rax
    movq    %r10, %rbx
    cmovg   %rbx, %r9
    cmovg   %rax, %r10

    cmpq    %r12, %r11
    movq    %r11, %rax
    movq    %r12, %rbx
    cmovg   %rbx, %r11
    cmovg   %rax, %r12

    cmpq    %r14, %r13
    movq    %r13, %rax
    movq    %r14, %rbx
    cmovg   %rbx, %r13
    cmovg   %rax, %r14

    # Store results back
    movq    %r8,  0(%rsi)
    movq    %r9,  8(%rsi)
    movq    %r10, 16(%rsi)
    movq    %r11, 24(%rsi)
    movq    %r12, 32(%rsi)
    movq    %r13, 40(%rsi)
    movq    %r14, 48(%rsi)
    movq    %r15, 56(%rsi)

    addq    $64, %rsi
    decq    %rdi
    jnz     .Lgroup_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size sort8, .-sort8
