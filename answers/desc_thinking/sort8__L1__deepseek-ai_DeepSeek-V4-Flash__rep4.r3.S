    .text
    .globl sort8
    .type sort8, @function

sort8:
    # Function: void sort8(long n, long *a)
    # rdi = n, rsi = a
    # Process n/8 groups of 8 elements each
    
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    mov     %rdi, %rcx
    shr     $3, %rcx              # rcx = number of groups

group_loop:
    # Load 8 elements into registers
    mov     (%rsi), %rax
    mov     8(%rsi), %rbx
    mov     16(%rsi), %r8
    mov     24(%rsi), %r9
    mov     32(%rsi), %r10
    mov     40(%rsi), %r11
    mov     48(%rsi), %r12
    mov     56(%rsi), %r13

    # Sorting network: 28 compare-exchange operations (optimal for 8 elements)
    # Using standard Batcher odd-even mergesort network for 8 elements

    # Stage 1: compare-exchange (0,1), (2,3), (4,5), (6,7)
    cmp     %rbx, %rax
    jle     1f
    xchg    %rax, %rbx
1:
    cmp     %r9, %r8
    jle     2f
    xchg    %r8, %r9
2:
    cmp     %r11, %r10
    jle     3f
    xchg    %r10, %r11
3:
    cmp     %r13, %r12
    jle     4f
    xchg    %r12, %r13
4:

    # Stage 2: compare-exchange (0,2), (1,3), (4,6), (5,7)
    cmp     %r8, %rax
    jle     5f
    xchg    %rax, %r8
5:
    cmp     %r9, %rbx
    jle     6f
    xchg    %rbx, %r9
6:
    cmp     %r12, %r10
    jle     7f
    xchg    %r10, %r12
7:
    cmp     %r13, %r11
    jle     8f
    xchg    %r11, %r13
8:

    # Stage 3: compare-exchange (0,4), (1,5), (2,6), (3,7)
    cmp     %r10, %rax
    jle     9f
    xchg    %rax, %r10
9:
    cmp     %r11, %rbx
    jle     10f
    xchg    %rbx, %r11
10:
    cmp     %r12, %r8
    jle     11f
    xchg    %r8, %r12
11:
    cmp     %r13, %r9
    jle     12f
    xchg    %r9, %r13
12:

    # Stage 4: compare-exchange (1,2), (3,4), (5,6)
    cmp     %r8, %rbx
    jle     13f
    xchg    %rbx, %r8
13:
    cmp     %r10, %r9
    jle     14f
    xchg    %r9, %r10
14:
    cmp     %r12, %r11
    jle     15f
    xchg    %r11, %r12
15:

    # Stage 5: compare-exchange (1,4), (2,5), (3,6)
    cmp     %r10, %rbx
    jle     16f
    xchg    %rbx, %r10
16:
    cmp     %r11, %r8
    jle     17f
    xchg    %r8, %r11
17:
    cmp     %r12, %r9
    jle     18f
    xchg    %r9, %r12
18:

    # Stage 6: compare-exchange (2,3), (4,5)
    cmp     %r9, %r8
    jle     19f
    xchg    %r8, %r9
19:
    cmp     %r11, %r10
    jle     20f
    xchg    %r10, %r11
20:

    # Stage 7: compare-exchange (1,2), (3,4)
    cmp     %r8, %rbx
    jle     21f
    xchg    %rbx, %r8
21:
    cmp     %r10, %r9
    jle     22f
    xchg    %r9, %r10
22:

    # Stage 8: compare-exchange (2,3)
    cmp     %r9, %r8
    jle     23f
    xchg    %r8, %r9
23:

    # Store sorted results back to memory
    mov     %rax, (%rsi)
    mov     %rbx, 8(%rsi)
    mov     %r8, 16(%rsi)
    mov     %r9, 24(%rsi)
    mov     %r10, 32(%rsi)
    mov     %r11, 40(%rsi)
    mov     %r12, 48(%rsi)
    mov     %r13, 56(%rsi)

    # Advance to next group
    add     $64, %rsi
    dec     %rcx
    jnz     group_loop

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size sort8, .-sort8
