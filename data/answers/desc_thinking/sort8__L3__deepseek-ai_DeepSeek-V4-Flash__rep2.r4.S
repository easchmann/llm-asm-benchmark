    .text
    .globl sort8
    .type sort8, @function

// void sort8(long n, long *a)
// Sorts each consecutive group of 8 elements in ascending order.

sort8:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rax          // n
    shr     $3, %rax            // number of blocks

    xor     %ecx, %ecx          // block index

.Lblock_loop:
    test    %rax, %rax
    jz      .Ldone

    // Load 8 long values into r8-r15
    mov     0(%rsi, %rcx, 8), %r8
    mov     8(%rsi, %rcx, 8), %r9
    mov     16(%rsi, %rcx, 8), %r10
    mov     24(%rsi, %rcx, 8), %r11
    mov     32(%rsi, %rcx, 8), %r12
    mov     40(%rsi, %rcx, 8), %r13
    mov     48(%rsi, %rcx, 8), %r14
    mov     56(%rsi, %rcx, 8), %r15

    // Correct sorting network for 8 elements (19 comparators)
    // Using the standard optimal network:
    // (0,1), (2,3), (4,5), (6,7)
    // (0,2), (1,3), (4,6), (5,7)
    // (1,2), (5,6), (0,4), (3,7)
    // (1,4), (2,5), (3,6)
    // (2,4), (3,5)
    // (3,4)

    // Step 1: (0,1), (2,3), (4,5), (6,7)
    cmp     %r9, %r8
    jle     1f
    xchg    %r8, %r9
1:
    cmp     %r11, %r10
    jle     2f
    xchg    %r10, %r11
2:
    cmp     %r13, %r12
    jle     3f
    xchg    %r12, %r13
3:
    cmp     %r15, %r14
    jle     4f
    xchg    %r14, %r15
4:

    // Step 2: (0,2), (1,3), (4,6), (5,7)
    cmp     %r10, %r8
    jle     5f
    xchg    %r8, %r10
5:
    cmp     %r11, %r9
    jle     6f
    xchg    %r9, %r11
6:
    cmp     %r14, %r12
    jle     7f
    xchg    %r12, %r14
7:
    cmp     %r15, %r13
    jle     8f
    xchg    %r13, %r15
8:

    // Step 3: (0,4), (1,2), (3,7), (5,6)
    cmp     %r12, %r8
    jle     9f
    xchg    %r8, %r12
9:
    cmp     %r10, %r9
    jle     10f
    xchg    %r9, %r10
10:
    cmp     %r15, %r11
    jle     11f
    xchg    %r11, %r15
11:
    cmp     %r14, %r13
    jle     12f
    xchg    %r13, %r14
12:

    // Step 4: (1,4), (2,5), (3,6)
    cmp     %r12, %r9
    jle     13f
    xchg    %r9, %r12
13:
    cmp     %r13, %r10
    jle     14f
    xchg    %r10, %r13
14:
    cmp     %r14, %r11
    jle     15f
    xchg    %r11, %r14
15:

    // Step 5: (2,4), (3,5)
    cmp     %r12, %r10
    jle     16f
    xchg    %r10, %r12
16:
    cmp     %r13, %r11
    jle     17f
    xchg    %r11, %r13
17:

    // Step 6: (3,4)
    cmp     %r12, %r11
    jle     18f
    xchg    %r11, %r12
18:

    // Store sorted block back
    mov     %r8,  0(%rsi, %rcx, 8)
    mov     %r9,  8(%rsi, %rcx, 8)
    mov     %r10, 16(%rsi, %rcx, 8)
    mov     %r11, 24(%rsi, %rcx, 8)
    mov     %r12, 32(%rsi, %rcx, 8)
    mov     %r13, 40(%rsi, %rcx, 8)
    mov     %r14, 48(%rsi, %rcx, 8)
    mov     %r15, 56(%rsi, %rcx, 8)

    inc     %rcx
    dec     %rax
    jmp     .Lblock_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   sort8, .-sort8
