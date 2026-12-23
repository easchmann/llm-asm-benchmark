    .text
    .globl sort8
    .type sort8, @function

sort8:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n, rsi = a
    # Compute group count = n / 8
    movq    %rdi, %rax
    shrq    $3, %rax               # rax = number of groups (n/8)

    # If no groups, return early
    testq   %rax, %rax
    jz      .Ldone

    # Outer loop: process each group
    # rbx = group counter (we use rbx as the loop counter)
    movq    %rax, %rbx             # rbx = group count
    # rsi already points to the start of the array (first group)

.Louter_loop:
    # Load 8 longs from current group into r8-r15
    movq    0(%rsi), %r8
    movq    8(%rsi), %r9
    movq    16(%rsi), %r10
    movq    24(%rsi), %r11
    movq    32(%rsi), %r12
    movq    40(%rsi), %r13
    movq    48(%rsi), %r14
    movq    56(%rsi), %r15

    # Sorting network for 8 elements (19 compare-exchange operations)
    # Steps based on optimal sorting network for n=8

    # Stage 1
    cmpq    %r9, %r8
    jle     1f
    xchgq   %r8, %r9
1:
    cmpq    %r11, %r10
    jle     2f
    xchgq   %r10, %r11
2:
    cmpq    %r13, %r12
    jle     3f
    xchgq   %r12, %r13
3:
    cmpq    %r15, %r14
    jle     4f
    xchgq   %r14, %r15
4:

    # Stage 2
    cmpq    %r10, %r8
    jle     5f
    xchgq   %r8, %r10
5:
    cmpq    %r12, %r9
    jle     6f
    xchgq   %r9, %r12
6:
    cmpq    %r14, %r11
    jle     7f
    xchgq   %r11, %r14
7:
    cmpq    %r15, %r13
    jle     8f
    xchgq   %r13, %r15
8:

    # Stage 3
    cmpq    %r9, %r8
    jle     9f
    xchgq   %r8, %r9
9:
    cmpq    %r11, %r10
    jle     10f
    xchgq   %r10, %r11
10:
    cmpq    %r13, %r12
    jle     11f
    xchgq   %r12, %r13
11:
    cmpq    %r15, %r14
    jle     12f
    xchgq   %r14, %r15
12:

    # Stage 4
    cmpq    %r12, %r8
    jle     13f
    xchgq   %r8, %r12
13:
    cmpq    %r13, %r9
    jle     14f
    xchgq   %r9, %r13
14:
    cmpq    %r14, %r10
    jle     15f
    xchgq   %r10, %r14
15:
    cmpq    %r15, %r11
    jle     16f
    xchgq   %r11, %r15
16:

    # Stage 5
    cmpq    %r10, %r8
    jle     17f
    xchgq   %r8, %r10
17:
    cmpq    %r12, %r9
    jle     18f
    xchgq   %r9, %r12
18:
    cmpq    %r14, %r11
    jle     19f
    xchgq   %r11, %r14
19:
    cmpq    %r15, %r13
    jle     20f
    xchgq   %r13, %r15
20:

    # Stage 6
    cmpq    %r9, %r8
    jle     21f
    xchgq   %r8, %r9
21:
    cmpq    %r11, %r10
    jle     22f
    xchgq   %r10, %r11
22:
    cmpq    %r13, %r12
    jle     23f
    xchgq   %r12, %r13
23:
    cmpq    %r15, %r14
    jle     24f
    xchgq   %r14, %r15
24:

    # Stage 7 (final pairwise)
    cmpq    %r11, %r9
    jle     25f
    xchgq   %r9, %r11
25:
    cmpq    %r14, %r12
    jle     26f
    xchgq   %r12, %r14
26:

    # Store sorted values back to memory
    movq    %r8,  0(%rsi)
    movq    %r9,  8(%rsi)
    movq    %r10, 16(%rsi)
    movq    %r11, 24(%rsi)
    movq    %r12, 32(%rsi)
    movq    %r13, 40(%rsi)
    movq    %r14, 48(%rsi)
    movq    %r15, 56(%rsi)

    # Advance to next group
    addq    $64, %rsi
    decq    %rbx
    jnz     .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size sort8, .-sort8
