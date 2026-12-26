    .text
    .globl sort8
    .type sort8, @function

sort8:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12     # r12 = n
    movq    %rsi, %r13     # r13 = a

    # r14 = number of blocks = n/8
    movq    %r12, %r14
    shrq    $3, %r14

    # rbx = block index
    xorq    %rbx, %rbx

    # Check if n/8 == 0 (n < 8)
    cmpq    $0, %r14
    je      .done

.block_loop:
    cmpq    %rbx, %r14
    je      .done

    # r15 = address of first element in block rbx
    leaq    (%r13, %rbx, 8), %r15

    # Load 8 elements
    movq    0(%r15), %rax
    movq    8(%r15), %rcx
    movq    16(%r15), %rdx
    movq    24(%r15), %r8
    movq    32(%r15), %r9
    movq    40(%r15), %r10
    movq    48(%r15), %r11
    movq    56(%r15), %rsi

    # Sort 8 values using bitonic sort network (width 8)
    # Bitonic sort for 8 elements:
    # Stage 1: Sort pairs (2-element sorts)
    # (0,1), (2,3), (4,5), (6,7)
    cmpq    %rcx, %rax
    jle     1f
    xchgq   %rax, %rcx
1:
    cmpq    %r8, %rdx
    jle     2f
    xchgq   %rdx, %r8
2:
    cmpq    %r10, %r9
    jle     3f
    xchgq   %r9, %r10
3:
    cmpq    %rsi, %r11
    jle     4f
    xchgq   %r11, %rsi
4:
    # Stage 2: Sort 4-element subsequences
    # (0,2), (1,3) - ascending within first 4
    cmpq    %rdx, %rax
    jle     5f
    xchgq   %rax, %rdx
5:
    cmpq    %r8, %rcx
    jle     6f
    xchgq   %rcx, %r8
6:
    # (0,1), (2,3) - finish first 4
    cmpq    %rcx, %rax
    jle     7f
    xchgq   %rax, %rcx
7:
    cmpq    %r8, %rdx
    jle     8f
    xchgq   %rdx, %r8
8:
    # (4,6), (5,7) - ascending within last 4
    cmpq    %r11, %r9
    jle     9f
    xchgq   %r9, %r11
9:
    cmpq    %rsi, %r10
    jle     10f
    xchgq   %r10, %rsi
10:
    # (4,5), (6,7) - finish last 4
    cmpq    %r10, %r9
    jle     11f
    xchgq   %r9, %r10
11:
    cmpq    %rsi, %r11
    jle     12f
    xchgq   %r11, %rsi
12:
    # Stage 3: Merge two sorted 4-element sequences into sorted 8
    # Compare positions: (0,4), (1,5), (2,6), (3,7)
    cmpq    %r9, %rax
    jle     13f
    xchgq   %rax, %r9
13:
    cmpq    %r10, %rcx
    jle     14f
    xchgq   %rcx, %r10
14:
    cmpq    %r11, %rdx
    jle     15f
    xchgq   %rdx, %r11
15:
    cmpq    %rsi, %r8
    jle     16f
    xchgq   %r8, %rsi
16:
    # Compare positions: (0,2), (1,3), (4,6), (5,7)
    cmpq    %rdx, %rax
    jle     17f
    xchgq   %rax, %rdx
17:
    cmpq    %r11, %rcx
    jle     18f
    xchgq   %rcx, %r11
18:
    cmpq    %rsi, %r9
    jle     19f
    xchgq   %r9, %rsi
19:
    cmpq    %r10, %r8
    jle     20f
    xchgq   %r8, %r10
20:
    # Compare positions: (0,1), (2,3), (4,5), (6,7)
    cmpq    %rcx, %rax
    jle     21f
    xchgq   %rax, %rcx
21:
    cmpq    %r11, %rdx
    jle     22f
    xchgq   %rdx, %r11
22:
    cmpq    %r10, %r9
    jle     23f
    xchgq   %r9, %r10
23:
    cmpq    %rsi, %r8
    jle     24f
    xchgq   %r8, %rsi
24:

    # Store back
    movq    %rax, 0(%r15)
    movq    %rcx, 8(%r15)
    movq    %rdx, 16(%r15)
    movq    %r8, 24(%r15)
    movq    %r9, 32(%r15)
    movq    %r10, 40(%r15)
    movq    %r11, 48(%r15)
    movq    %rsi, 56(%r15)

    incq    %rbx
    jmp     .block_loop

.done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size sort8, .-sort8
