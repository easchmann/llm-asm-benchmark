# sort8: void sort8(long n, long *a)
# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention
# n is a positive multiple of 8

    .text
    .globl sort8
    .type sort8, @function

sort8:
    # Save callee-saved registers: rbx, rbp, r12-r15
    # We also need a temp register; let's use r11 as temp
    # We need to store: r12, r13, r14, r15, rbp, rbx
    # Let's set up stack frame for saving these 6 registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n, rsi = a
    # Use rsi as the current block pointer
    # Use rdi as the remaining n counter (we'll decrement by 8)
    # Use r12 as v[0], r13 as v[1], r14 as v[2], r15 as v[3]
    # Use rbx as v[4], rbp as v[5], r11 as v[6], rax as v[7]
    # r10 as temp for swaps

    testq   %rdi, %rdi
    je      .Ldone

.Louter:
    # Load 8 long values from current block
    # r12 = v[0], r13 = v[1], r14 = v[2], r15 = v[3]
    # rbx = v[4], rbp = v[5], r11 = v[6], rax = v[7]
    # r10 is temp for swaps

    movq    0(%rsi), %r12
    movq    8(%rsi), %r13
    movq    16(%rsi), %r14
    movq    24(%rsi), %r15
    movq    32(%rsi), %rbx
    movq    40(%rsi), %rbp
    movq    48(%rsi), %r11
    movq    56(%rsi), %rax

    # Comparator 0: {0, 1} => r12 (v0), r13 (v1)
    cmpq    %r13, %r12
    jle     .Lskip0
    movq    %r12, %r10
    movq    %r13, %r12
    movq    %r10, %r13
    .Lskip0:

    # Comparator 1: {2, 3} => r14 (v2), r15 (v3)
    cmpq    %r15, %r14
    jle     .Lskip1
    movq    %r14, %r10
    movq    %r15, %r14
    movq    %r10, %r15
    .Lskip1:

    # Comparator 2: {4, 5} => rbx (v4), rbp (v5)
    cmpq    %rbp, %rbx
    jle     .Lskip2
    movq    %rbx, %r10
    movq    %rbp, %rbx
    movq    %r10, %rbp
    .Lskip2:

    # Comparator 3: {6, 7} => r11 (v6), rax (v7)
    cmpq    %rax, %r11
    jle     .Lskip3
    movq    %r11, %r10
    movq    %rax, %r11
    movq    %r10, %rax
    .Lskip3:

    # Comparator 4: {0, 2} => r12 (v0), r14 (v2)
    cmpq    %r14, %r12
    jle     .Lskip4
    movq    %r12, %r10
    movq    %r14, %r12
    movq    %r10, %r14
    .Lskip4:

    # Comparator 5: {1, 3} => r13 (v1), r15 (v3)
    cmpq    %r15, %r13
    jle     .Lskip5
    movq    %r13, %r10
    movq    %r15, %r13
    movq    %r10, %r15
    .Lskip5:

    # Comparator 6: {4, 6} => rbx (v4), r11 (v6)
    cmpq    %r11, %rbx
    jle     .Lskip6
    movq    %rbx, %r10
    movq    %r11, %rbx
    movq    %r10, %r11
    .Lskip6:

    # Comparator 7: {5, 7} => rbp (v5), rax (v7)
    cmpq    %rax, %rbp
    jle     .Lskip7
    movq    %rbp, %r10
    movq    %rax, %rbp
    movq    %r10, %rax
    .Lskip7:

    # Comparator 8: {1, 2} => r13 (v1), r14 (v2)
    cmpq    %r14, %r13
    jle     .Lskip8
    movq    %r13, %r10
    movq    %r14, %r13
    movq    %r10, %r14
    .Lskip8:

    # Comparator 9: {5, 6} => rbp (v5), r11 (v6)
    cmpq    %r11, %rbp
    jle     .Lskip9
    movq    %rbp, %r10
    movq    %r11, %rbp
    movq    %r10, %r11
    .Lskip9:

    # Comparator 10: {0, 4} => r12 (v0), rbx (v4)
    cmpq    %rbx, %r12
    jle     .Lskip10
    movq    %r12, %r10
    movq    %rbx, %r12
    movq    %r10, %rbx
    .Lskip10:

    # Comparator 11: {3, 7} => r15 (v3), rax (v7)
    cmpq    %rax, %r15
    jle     .Lskip11
    movq    %r15, %r10
    movq    %rax, %r15
    movq    %r10, %rax
    .Lskip11:

    # Comparator 12: {1, 5} => r13 (v1), rbp (v5)
    cmpq    %rbp, %r13
    jle     .Lskip12
    movq    %r13, %r10
    movq    %rbp, %r13
    movq    %r10, %rbp
    .Lskip12:

    # Comparator 13: {2, 6} => r14 (v2), r11 (v6)
    cmpq    %r11, %r14
    jle     .Lskip13
    movq    %r14, %r10
    movq    %r11, %r14
    movq    %r10, %r11
    .Lskip13:

    # Comparator 14: {1, 4} => r13 (v1), rbx (v4)
    cmpq    %rbx, %r13
    jle     .Lskip14
    movq    %r13, %r10
    movq    %rbx, %r13
    movq    %r10, %rbx
    .Lskip14:

    # Comparator 15: {3, 6} => r15 (v3), r11 (v6)
    cmpq    %r11, %r15
    jle     .Lskip15
    movq    %r15, %r10
    movq    %r11, %r15
    movq    %r10, %r11
    .Lskip15:

    # Comparator 16: {2, 4} => r14 (v2), rbx (v4)
    cmpq    %rbx, %r14
    jle     .Lskip16
    movq    %r14, %r10
    movq    %rbx, %r14
    movq    %r10, %rbx
    .Lskip16:

    # Comparator 17: {3, 5} => r15 (v3), rbp (v5)
    cmpq    %rbp, %r15
    jle     .Lskip17
    movq    %r15, %r10
    movq    %rbp, %r15
    movq    %r10, %rbp
    .Lskip17:

    # Comparator 18: {3, 4} => r15 (v3), rbx (v4)
    cmpq    %rbx, %r15
    jle     .Lskip18
    movq    %r15, %r10
    movq    %rbx, %r15
    movq    %r10, %rbx
    .Lskip18:

    # Store back to memory
    movq    %r12, 0(%rsi)
    movq    %r13, 8(%rsi)
    movq    %r14, 16(%rsi)
    movq    %r15, 24(%rsi)
    movq    %rbx, 32(%rsi)
    movq    %rbp, 40(%rsi)
    movq    %r11, 48(%rsi)
    movq    %rax, 56(%rsi)

    # Advance to next block
    addq    $64, %rsi
    subq    $8, %rdi
    jne     .Louter

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx

    ret

    .size sort8, .-sort8
