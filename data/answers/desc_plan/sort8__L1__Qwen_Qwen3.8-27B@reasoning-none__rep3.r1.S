/*
 * sort8(long n, long *a)
 * Sorts each group of 8 consecutive 64-bit integers in ascending order.
 * n is a positive multiple of 8.
 *
 * System V calling convention:
 *   %rdi = n
 *   %rsi = a
 *
 * All callee-saved registers are preserved.
 * Uses only SSE2 instructions for compatibility.
 */

    .text
    .globl sort8
    .type sort8, @function

sort8:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # %rdi = n, %rsi = a
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = a (base pointer, will be modified)

    # Compute end pointer: a + n * 8
    leaq    (%r13, %r12, 8), %r14   # r14 = a + n * 8 (end pointer)

    # If n is 0, we're done (though problem says positive)
    testq   %r12, %r12
    je      .Ldone

.Lloop:
    # Current group starts at %r13
    # Load 8 64-bit values into GP registers
    # We use: r15, rax, rcx, rdx, r8, r9, r10, r11
    movq    (%r13), %r15        # r15 = a[0]
    movq    8(%r13), %rax       # rax = a[1]
    movq    16(%r13), %rcx      # rcx = a[2]
    movq    24(%r13), %rdx      # rdx = a[3]
    movq    32(%r13), %r8       # r8 = a[4]
    movq    40(%r13), %r9       # r9 = a[5]
    movq    48(%r13), %r10      # r10 = a[6]
    movq    56(%r13), %r11      # r11 = a[7]

    # Sort r15, rax, rcx, rdx, r8, r9, r10, r11 using bubble sort
    # 7 passes, each bubbling the max to the end of the unsorted portion

    # Pass 1: compare (0,1), (1,2), (2,3), (3,4), (4,5), (5,6), (6,7)
    cmpq    %rax, %r15
    jle     1f
    xchgq   %r15, %rax
1:
    cmpq    %rcx, %rax
    jle     2f
    xchgq   %rax, %rcx
2:
    cmpq    %rdx, %rcx
    jle     3f
    xchgq   %rcx, %rdx
3:
    cmpq    %r8, %rdx
    jle     4f
    xchgq   %rdx, %r8
4:
    cmpq    %r9, %r8
    jle     5f
    xchgq   %r8, %r9
5:
    cmpq    %r10, %r9
    jle     6f
    xchgq   %r9, %r10
6:
    cmpq    %r11, %r10
    jle     7f
    xchgq   %r10, %r11
7:

    # Pass 2: compare (0,1), (1,2), (2,3), (3,4), (4,5), (5,6)
    cmpq    %rax, %r15
    jle     8f
    xchgq   %r15, %rax
8:
    cmpq    %rcx, %rax
    jle     9f
    xchgq   %rax, %rcx
9:
    cmpq    %rdx, %rcx
    jle     10f
    xchgq   %rcx, %rdx
10:
    cmpq    %r8, %rdx
    jle     11f
    xchgq   %rdx, %r8
11:
    cmpq    %r9, %r8
    jle     12f
    xchgq   %r8, %r9
12:
    cmpq    %r10, %r9
    jle     13f
    xchgq   %r9, %r10
13:

    # Pass 3: compare (0,1), (1,2), (2,3), (3,4), (4,5)
    cmpq    %rax, %r15
    jle     14f
    xchgq   %r15, %rax
14:
    cmpq    %rcx, %rax
    jle     15f
    xchgq   %rax, %rcx
15:
    cmpq    %rdx, %rcx
    jle     16f
    xchgq   %rcx, %rdx
16:
    cmpq    %r8, %rdx
    jle     17f
    xchgq   %rdx, %r8
17:
    cmpq    %r9, %r8
    jle     18f
    xchgq   %r8, %r9
18:

    # Pass 4: compare (0,1), (1,2), (2,3), (3,4)
    cmpq    %rax, %r15
    jle     19f
    xchgq   %r15, %rax
19:
    cmpq    %rcx, %rax
    jle     20f
    xchgq   %rax, %rcx
20:
    cmpq    %rdx, %rcx
    jle     21f
    xchgq   %rcx, %rdx
21:
    cmpq    %r8, %rdx
    jle     22f
    xchgq   %rdx, %r8
22:

    # Pass 5: compare (0,1), (1,2), (2,3)
    cmpq    %rax, %r15
    jle     23f
    xchgq   %r15, %rax
23:
    cmpq    %rcx, %rax
    jle     24f
    xchgq   %rax, %rcx
24:
    cmpq    %rdx, %rcx
    jle     25f
    xchgq   %rcx, %rdx
25:

    # Pass 6: compare (0,1), (1,2)
    cmpq    %rax, %r15
    jle     26f
    xchgq   %r15, %rax
26:
    cmpq    %rcx, %rax
    jle     27f
    xchgq   %rax, %rcx
27:

    # Pass 7: compare (0,1)
    cmpq    %rax, %r15
    jle     28f
    xchgq   %r15, %rax
28:

    # Store the sorted values back
    movq    %r15, (%r13)
    movq    %rax, 8(%r13)
    movq    %rcx, 16(%r13)
    movq    %rdx, 24(%r13)
    movq    %r8, 32(%r13)
    movq    %r9, 40(%r13)
    movq    %r10, 48(%r13)
    movq    %r11, 56(%r13)

    # Advance to next group
    addq    $64, %r13

    # Check if done
    cmpq    %r14, %r13
    jl      .Lloop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size sort8, .-sort8
