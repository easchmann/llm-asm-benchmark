    .text
    .globl sort8
    .type sort8, @function

sort8:
    # void sort8(long n, long *a)
    # System V: rdi = n, rsi = a
    # n is a positive multiple of 8
    # For each block of 8, sort the 8 elements in place.

    # Push callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r8         # r8 = n
    movq    %rsi, %rbx        # rbx = a

.Lloop:
    # Process one block of 8 elements at rbx
    # Load 8 longs into r9..r15 and one more temp
    movq    0(%rbx),  %r9
    movq    8(%rbx),  %r10
    movq    16(%rbx), %r11
    movq    24(%rbx), %r12
    movq    32(%rbx), %r13
    movq    40(%rbx), %r14
    movq    48(%rbx), %r15
    movq    56(%rbx), %r8

    # Sort r9, r10, r11, r12, r13, r14, r15, r8 in ascending order
    # Using insertion sort:
    # i=1 (r10): compare with r9
    cmpq    %r9, %r10
    jle     1f
    xchgq   %r9, %r10
1:
    # i=2 (r11): compare with r10, then r9
    cmpq    %r10, %r11
    jle     2a
    xchgq   %r10, %r11
    cmpq    %r9, %r11
    jle     2b
    xchgq   %r9, %r11
2a:
    cmpq    %r9, %r11
    jle     2b
    xchgq   %r9, %r11
2b:
    # i=3 (r12): compare with r11, r10, r9
    cmpq    %r11, %r12
    jle     3a
    xchgq   %r11, %r12
    cmpq    %r10, %r12
    jle     3b
    xchgq   %r10, %r12
    cmpq    %r9, %r12
    jle     3c
    xchgq   %r9, %r12
3a:
    cmpq    %r10, %r12
    jle     3b
    xchgq   %r10, %r12
    cmpq    %r9, %r12
    jle     3c
    xchgq   %r9, %r12
3b:
    cmpq    %r9, %r12
    jle     3c
    xchgq   %r9, %r12
3c:
    # i=4 (r13): compare with r12, r11, r10, r9
    cmpq    %r12, %r13
    jle     4a
    xchgq   %r12, %r13
    cmpq    %r11, %r13
    jle     4b
    xchgq   %r11, %r13
    cmpq    %r10, %r13
    jle     4c
    xchgq   %r10, %r13
    cmpq    %r9, %r13
    jle     4d
    xchgq   %r9, %r13
4a:
    cmpq    %r11, %r13
    jle     4b
    xchgq   %r11, %r13
    cmpq    %r10, %r13
    jle     4c
    xchgq   %r10, %r13
    cmpq    %r9, %r13
    jle     4d
    xchgq   %r9, %r13
4b:
    cmpq    %r10, %r13
    jle     4c
    xchgq   %r10, %r13
    cmpq    %r9, %r13
    jle     4d
    xchgq   %r9, %r13
4c:
    cmpq    %r9, %r13
    jle     4d
    xchgq   %r9, %r13
4d:
    # i=5 (r14): compare with r13, r12, r11, r10, r9
    cmpq    %r13, %r14
    jle     5a
    xchgq   %r13, %r14
    cmpq    %r12, %r14
    jle     5b
    xchgq   %r12, %r14
    cmpq    %r11, %r14
    jle     5c
    xchgq   %r11, %r14
    cmpq    %r10, %r14
    jle     5d
    xchgq   %r10, %r14
    cmpq    %r9, %r14
    jle     5e
    xchgq   %r9, %r14
5a:
    cmpq    %r12, %r14
    jle     5b
    xchgq   %r12, %r14
    cmpq    %r11, %r14
    jle     5c
    xchgq   %r11, %r14
    cmpq    %r10, %r14
    jle     5d
    xchgq   %r10, %r14
    cmpq    %r9, %r14
    jle     5e
    xchgq   %r9, %r14
5b:
    cmpq    %r11, %r14
    jle     5c
    xchgq   %r11, %r14
    cmpq    %r10, %r14
    jle     5d
    xchgq   %r10, %r14
    cmpq    %r9, %r14
    jle     5e
    xchgq   %r9, %r14
5c:
    cmpq    %r10, %r14
    jle     5d
    xchgq   %r10, %r14
    cmpq    %r9, %r14
    jle     5e
    xchgq   %r9, %r14
5d:
    cmpq    %r9, %r14
    jle     5e
    xchgq   %r9, %r14
5e:
    # i=6 (r15): compare with r14, r13, r12, r11, r10, r9
    cmpq    %r14, %r15
    jle     6a
    xchgq   %r14, %r15
    cmpq    %r13, %r15
    jle     6b
    xchgq   %r13, %r15
    cmpq    %r12, %r15
    jle     6c
    xchgq   %r12, %r15
    cmpq    %r11, %r15
    jle     6d
    xchgq   %r11, %r15
    cmpq    %r10, %r15
    jle     6e
    xchgq   %r10, %r15
    cmpq    %r9, %r15
    jle     6f
    xchgq   %r9, %r15
6a:
    cmpq    %r13, %r15
    jle     6b
    xchgq   %r13, %r15
    cmpq    %r12, %r15
    jle     6c
    xchgq   %r12, %r15
    cmpq    %r11, %r15
    jle     6d
    xchgq   %r11, %r15
    cmpq    %r10, %r15
    jle     6e
    xchgq   %r10, %r15
    cmpq    %r9, %r15
    jle     6f
    xchgq   %r9, %r15
6b:
    cmpq    %r12, %r15
    jle     6c
    xchgq   %r12, %r15
    cmpq    %r11, %r15
    jle     6d
    xchgq   %r11, %r15
    cmpq    %r10, %r15
    jle     6e
    xchgq   %r10, %r15
    cmpq    %r9, %r15
    jle     6f
    xchgq   %r9, %r15
6c:
    cmpq    %r11, %r15
    jle     6d
    xchgq   %r11, %r15
    cmpq    %r10, %r15
    jle     6e
    xchgq   %r10, %r15
    cmpq    %r9, %r15
    jle     6f
    xchgq   %r9, %r15
6d:
    cmpq    %r10, %r15
    jle     6e
    xchgq   %r10, %r15
    cmpq    %r9, %r15
    jle     6f
    xchgq   %r9, %r15
6e:
    cmpq    %r9, %r15
    jle     6f
    xchgq   %r9, %r15
6f:
    # i=7 (r8): compare with r15, r14, r13, r12, r11, r10, r9
    cmpq    %r15, %r8
    jle     7a
    xchgq   %r15, %r8
    cmpq    %r14, %r8
    jle     7b
    xchgq   %r14, %r8
    cmpq    %r13, %r8
    jle     7c
    xchgq   %r13, %r8
    cmpq    %r12, %r8
    jle     7d
    xchgq   %r12, %r8
    cmpq    %r11, %r8
    jle     7e
    xchgq   %r11, %r8
    cmpq    %r10, %r8
    jle     7f
    xchgq   %r10, %r8
    cmpq    %r9, %r8
    jle     7g
    xchgq   %r9, %r8
7a:
    cmpq    %r14, %r8
    jle     7b
    xchgq   %r14, %r8
    cmpq    %r13, %r8
    jle     7c
    xchgq   %r13, %r8
    cmpq    %r12, %r8
    jle     7d
    xchgq   %r12, %r8
    cmpq    %r11, %r8
    jle     7e
    xchgq   %r11, %r8
    cmpq    %r10, %r8
    jle     7f
    xchgq   %r10, %r8
    cmpq    %r9, %r8
    jle     7g
    xchgq   %r9, %r8
7b:
    cmpq    %r13, %r8
    jle     7c
    xchgq   %r13, %r8
    cmpq    %r12, %r8
    jle     7d
    xchgq   %r12, %r8
    cmpq    %r11, %r8
    jle     7e
    xchgq   %r11, %r8
    cmpq    %r10, %r8
    jle     7f
    xchgq   %r10, %r8
    cmpq    %r9, %r8
    jle     7g
    xchgq   %r9, %r8
7c:
    cmpq    %r12, %r8
    jle     7d
    xchgq   %r12, %r8
    cmpq    %r11, %r8
    jle     7e
    xchgq   %r11, %r8
    cmpq    %r10, %r8
    jle     7f
    xchgq   %r10, %r8
    cmpq    %r9, %r8
    jle     7g
    xchgq   %r9, %r8
7d:
    cmpq    %r11, %r8
    jle     7e
    xchgq   %r11, %r8
    cmpq    %r10, %r8
    jle     7f
    xchgq   %r10, %r8
    cmpq    %r9, %r8
    jle     7g
    xchgq   %r9, %r8
7e:
    cmpq    %r10, %r8
    jle     7f
    xchgq   %r10, %r8
    cmpq    %r9, %r8
    jle     7g
    xchgq   %r9, %r8
7f:
    cmpq    %r9, %r8
    jle     7g
    xchgq   %r9, %r8
7g:

    # Store back
    movq    %r9,  0(%rbx)
    movq    %r10, 8(%rbx)
    movq    %r11, 16(%rbx)
    movq    %r12, 24(%rbx)
    movq    %r13, 32(%rbx)
    movq    %r14, 40(%rbx)
    movq    %r15, 48(%rbx)
    movq    %r8,  56(%rbx)

    # Advance to next block
    addq    $64, %rbx
    subq    $8, %r8
    jne     .Lloop

    # Pop callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    ret
    .size sort8, .-sort8
