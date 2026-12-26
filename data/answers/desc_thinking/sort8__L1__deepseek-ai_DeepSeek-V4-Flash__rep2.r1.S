    .text
    .globl sort8
    .type sort8, @function

// void sort8(long n, long *a)
// rdi = n, rsi = a
sort8:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rcx          // rcx = n
    shrq    $3, %rcx            // rcx = number of groups

    movq    %rsi, %r8           // r8 = current group pointer

1:  // group loop
    testq   %rcx, %rcx
    jz      3f

    // Load 8 longs into GPRs
    movq    (%r8), %rax
    movq    8(%r8), %rbx
    movq    16(%r8), %rcx
    movq    24(%r8), %rdx
    movq    32(%r8), %r9
    movq    40(%r8), %r10
    movq    48(%r8), %r11
    movq    56(%r8), %r12

    // 8-element sorting network (19 compare-exchanges)
    // (0,1)
    cmpq    %rbx, %rax
    jle     2f
    xchgq   %rax, %rbx
2:
    // (2,3)
    cmpq    %rdx, %rcx
    jle     3f
    xchgq   %rcx, %rdx
3:
    // (4,5)
    cmpq    %r10, %r9
    jle     4f
    xchgq   %r9, %r10
4:
    // (6,7)
    cmpq    %r12, %r11
    jle     5f
    xchgq   %r11, %r12
5:
    // (0,2)
    cmpq    %rcx, %rax
    jle     6f
    xchgq   %rax, %rcx
6:
    // (1,3)
    cmpq    %rdx, %rbx
    jle     7f
    xchgq   %rbx, %rdx
7:
    // (4,6)
    cmpq    %r11, %r9
    jle     8f
    xchgq   %r9, %r11
8:
    // (5,7)
    cmpq    %r12, %r10
    jle     9f
    xchgq   %r10, %r12
9:
    // (0,4)
    cmpq    %r9, %rax
    jle     10f
    xchgq   %rax, %r9
10:
    // (1,5)
    cmpq    %r10, %rbx
    jle     11f
    xchgq   %rbx, %r10
11:
    // (2,6)
    cmpq    %r11, %rcx
    jle     12f
    xchgq   %rcx, %r11
12:
    // (3,7)
    cmpq    %r12, %rdx
    jle     13f
    xchgq   %rdx, %r12
13:
    // (2,4)
    cmpq    %r9, %rcx
    jle     14f
    xchgq   %rcx, %r9
14:
    // (3,5)
    cmpq    %r10, %rdx
    jle     15f
    xchgq   %rdx, %r10
15:
    // (1,4)
    cmpq    %r9, %rbx
    jle     16f
    xchgq   %rbx, %r9
16:
    // (1,2)
    cmpq    %rcx, %rbx
    jle     17f
    xchgq   %rbx, %rcx
17:
    // (3,6)
    cmpq    %r11, %rdx
    jle     18f
    xchgq   %rdx, %r11
18:
    // (5,6)
    cmpq    %r11, %r10
    jle     19f
    xchgq   %r10, %r11
19:
    // (3,4)
    cmpq    %r9, %rdx
    jle     20f
    xchgq   %rdx, %r9
20:
    // (2,3) final check — already done, but keep for safety

    // Store sorted results back
    movq    %rax, (%r8)
    movq    %rbx, 8(%r8)
    movq    %rcx, 16(%r8)
    movq    %rdx, 24(%r8)
    movq    %r9,  32(%r8)
    movq    %r10, 40(%r8)
    movq    %r11, 48(%r8)
    movq    %r12, 56(%r8)

    addq    $64, %r8
    decq    %rcx
    jmp     1b

3:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size sort8, .-sort8
