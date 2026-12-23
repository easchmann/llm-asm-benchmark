    .text
    .globl sort8
    .type sort8, @function

sort8:
    # void sort8(long n, long *a)
    # System V: rdi = n, rsi = a
    # n is a positive multiple of 8
    # For each block of 8, sort the 8 elements in place.

    # rdi = n, rsi = a
    movq    %rdi, %rax        # rax = n
    movq    %rsi, %rbx        # rbx = a

.Lloop:
    # Process one block of 8 elements at rbx
    # Load 8 longs into r8..r15
    movq    0(%rbx),  %r8
    movq    8(%rbx),  %r9
    movq    16(%rbx), %r10
    movq    24(%rbx), %r11
    movq    32(%rbx), %r12
    movq    40(%rbx), %r13
    movq    48(%rbx), %r14
    movq    56(%rbx), %r15

    # Sort r8, r9, r10, r11, r12, r13, r14, r15 in ascending order
    # Using insertion sort:
    # i=1 (r9): compare with r8
    cmpq    %r8, %r9
    jle     1f
    movq    %r9, %r8
1:
    # i=2 (r10): compare with r9, then r8
    cmpq    %r9, %r10
    jle     2f
    movq    %r10, %r9
    cmpq    %r8, %r10
    jle     2f
    movq    %r10, %r8
2:
    # i=3 (r11): compare with r10, r9, r8
    cmpq    %r10, %r11
    jle     3f
    movq    %r11, %r10
    cmpq    %r9, %r11
    jle     3f
    movq    %r11, %r9
    cmpq    %r8, %r11
    jle     3f
    movq    %r11, %r8
3:
    # i=4 (r12): compare with r11, r10, r9, r8
    cmpq    %r11, %r12
    jle     4f
    movq    %r12, %r11
    cmpq    %r10, %r12
    jle     4f
    movq    %r12, %r10
    cmpq    %r9, %r12
    jle     4f
    movq    %r12, %r9
    cmpq    %r8, %r12
    jle     4f
    movq    %r12, %r8
4:
    # i=5 (r13): compare with r12, r11, r10, r9, r8
    cmpq    %r12, %r13
    jle     5f
    movq    %r13, %r12
    cmpq    %r11, %r13
    jle     5f
    movq    %r13, %r11
    cmpq    %r10, %r13
    jle     5f
    movq    %r13, %r10
    cmpq    %r9, %r13
    jle     5f
    movq    %r13, %r9
    cmpq    %r8, %r13
    jle     5f
    movq    %r13, %r8
5:
    # i=6 (r14): compare with r13, r12, r11, r10, r9, r8
    cmpq    %r13, %r14
    jle     6f
    movq    %r14, %r13
    cmpq    %r12, %r14
    jle     6f
    movq    %r14, %r12
    cmpq    %r11, %r14
    jle     6f
    movq    %r14, %r11
    cmpq    %r10, %r14
    jle     6f
    movq    %r14, %r10
    cmpq    %r9, %r14
    jle     6f
    movq    %r14, %r9
    cmpq    %r8, %r14
    jle     6f
    movq    %r14, %r8
6:
    # i=7 (r15): compare with r14, r13, r12, r11, r10, r9, r8
    cmpq    %r14, %r15
    jle     7f
    movq    %r15, %r14
    cmpq    %r13, %r15
    jle     7f
    movq    %r15, %r13
    cmpq    %r12, %r15
    jle     7f
    movq    %r15, %r12
    cmpq    %r11, %r15
    jle     7f
    movq    %r15, %r11
    cmpq    %r10, %r15
    jle     7f
    movq    %r15, %r10
    cmpq    %r9, %r15
    jle     7f
    movq    %r15, %r9
    cmpq    %r8, %r15
    jle     7f
    movq    %r15, %r8
7:
    # Store back
    movq    %r8,  0(%rbx)
    movq    %r9,  8(%rbx)
    movq    %r10, 16(%rbx)
    movq    %r11, 24(%rbx)
    movq    %r12, 32(%rbx)
    movq    %r13, 40(%rbx)
    movq    %r14, 48(%rbx)
    movq    %r15, 56(%rbx)

    # Advance to next block
    addq    $64, %rbx
    subq    $8, %rax
    jne     .Lloop

    ret
    .size sort8, .-sort8
