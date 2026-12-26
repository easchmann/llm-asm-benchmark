# sort8: void sort8(long n, long *a)
# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention
# n is a positive multiple of 8

    .text
    .globl sort8
    .type sort8, @function

sort8:
    # rdi = n, rsi = a
    # Use rsi as the current block pointer
    # Use rdi as the remaining n counter (we'll decrement by 8)

    testq   %rdi, %rdi
    je      .Ldone

.Louter:
    # Load 8 long values from current block
    # rax = v[0], rbx = v[1], r12 = v[2], r13 = v[3]
    # r14 = v[4], r15 = v[5], rbp = v[6], r9 = v[7]
    # r10 is temp for swaps

    movq    0(%rsi), %rax
    movq    8(%rsi), %rbx
    movq    16(%rsi), %r12
    movq    24(%rsi), %r13
    movq    32(%rsi), %r14
    movq    40(%rsi), %r15
    movq    48(%rsi), %rbp
    movq    56(%rsi), %r9

    # Comparator 0: {0, 1} => rax (v0), rbx (v1)
    cmpq    %rbx, %rax
    jle     .Lskip0
    movq    %rax, %r10
    movq    %rbx, %rax
    movq    %r10, %rbx
    .Lskip0:

    # Comparator 1: {2, 3} => r12 (v2), r13 (v3)
    cmpq    %r13, %r12
    jle     .Lskip1
    movq    %r12, %r10
    movq    %r13, %r12
    movq    %r10, %r13
    .Lskip1:

    # Comparator 2: {4, 5} => r14 (v4), r15 (v5)
    cmpq    %r15, %r14
    jle     .Lskip2
    movq    %r14, %r10
    movq    %r15, %r14
    movq    %r10, %r15
    .Lskip2:

    # Comparator 3: {6, 7} => rbp (v6), r9 (v7)
    cmpq    %r9, %rbp
    jle     .Lskip3
    movq    %rbp, %r10
    movq    %r9, %rbp
    movq    %r10, %r9
    .Lskip3:

    # Comparator 4: {0, 2} => rax (v0), r12 (v2)
    cmpq    %r12, %rax
    jle     .Lskip4
    movq    %rax, %r10
    movq    %r12, %rax
    movq    %r10, %r12
    .Lskip4:

    # Comparator 5: {1, 3} => rbx (v1), r13 (v3)
    cmpq    %r13, %rbx
    jle     .Lskip5
    movq    %rbx, %r10
    movq    %r13, %rbx
    movq    %r10, %r13
    .Lskip5:

    # Comparator 6: {4, 6} => r14 (v4), rbp (v6)
    cmpq    %rbp, %r14
    jle     .Lskip6
    movq    %r14, %r10
    movq    %rbp, %r14
    movq    %r10, %rbp
    .Lskip6:

    # Comparator 7: {5, 7} => r15 (v5), r9 (v7)
    cmpq    %r9, %r15
    jle     .Lskip7
    movq    %r15, %r10
    movq    %r9, %r15
    movq    %r10, %r9
    .Lskip7:

    # Comparator 8: {1, 2} => rbx (v1), r12 (v2)
    cmpq    %r12, %rbx
    jle     .Lskip8
    movq    %rbx, %r10
    movq    %r12, %rbx
    movq    %r10, %r12
    .Lskip8:

    # Comparator 9: {5, 6} => r15 (v5), rbp (v6)
    cmpq    %rbp, %r15
    jle     .Lskip9
    movq    %r15, %r10
    movq    %rbp, %r15
    movq    %r10, %rbp
    .Lskip9:

    # Comparator 10: {0, 4} => rax (v0), r14 (v4)
    cmpq    %r14, %rax
    jle     .Lskip10
    movq    %rax, %r10
    movq    %r14, %rax
    movq    %r10, %r14
    .Lskip10:

    # Comparator 11: {3, 7} => r13 (v3), r9 (v7)
    cmpq    %r9, %r13
    jle     .Lskip11
    movq    %r13, %r10
    movq    %r9, %r13
    movq    %r10, %r9
    .Lskip11:

    # Comparator 12: {1, 5} => rbx (v1), r15 (v5)
    cmpq    %r15, %rbx
    jle     .Lskip12
    movq    %rbx, %r10
    movq    %r15, %rbx
    movq    %r10, %r15
    .Lskip12:

    # Comparator 13: {2, 6} => r12 (v2), rbp (v6)
    cmpq    %rbp, %r12
    jle     .Lskip13
    movq    %r12, %r10
    movq    %rbp, %r12
    movq    %r10, %rbp
    .Lskip13:

    # Comparator 14: {1, 4} => rbx (v1), r14 (v4)
    cmpq    %r14, %rbx
    jle     .Lskip14
    movq    %rbx, %r10
    movq    %r14, %rbx
    movq    %r10, %r14
    .Lskip14:

    # Comparator 15: {3, 6} => r13 (v3), rbp (v6)
    cmpq    %rbp, %r13
    jle     .Lskip15
    movq    %r13, %r10
    movq    %rbp, %r13
    movq    %r10, %rbp
    .Lskip15:

    # Comparator 16: {2, 4} => r12 (v2), r14 (v4)
    cmpq    %r14, %r12
    jle     .Lskip16
    movq    %r12, %r10
    movq    %r14, %r12
    movq    %r10, %r14
    .Lskip16:

    # Comparator 17: {3, 5} => r13 (v3), r15 (v5)
    cmpq    %r15, %r13
    jle     .Lskip17
    movq    %r13, %r10
    movq    %r15, %r13
    movq    %r10, %r15
    .Lskip17:

    # Comparator 18: {3, 4} => r13 (v3), r14 (v4)
    cmpq    %r14, %r13
    jle     .Lskip18
    movq    %r13, %r10
    movq    %r14, %r13
    movq    %r10, %r14
    .Lskip18:

    # Store back to memory
    movq    %rax, 0(%rsi)
    movq    %rbx, 8(%rsi)
    movq    %r12, 16(%rsi)
    movq    %r13, 24(%rsi)
    movq    %r14, 32(%rsi)
    movq    %r15, 40(%rsi)
    movq    %rbp, 48(%rsi)
    movq    %r9, 56(%rsi)

    # Advance to next block
    addq    $64, %rsi
    subq    $8, %rdi
    jne     .Louter

    ret

.Ldone:
    ret

    .size sort8, .-sort8
