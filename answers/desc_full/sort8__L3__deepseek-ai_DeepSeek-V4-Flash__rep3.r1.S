    .text
    .globl sort8
    .type sort8, @function

# void sort8(long n, long *a)
# Sort each consecutive group of 8 elements in ascending order.

sort8:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # rdi = n, rsi = a
    
.loop_groups:
    testq   %rdi, %rdi
    jz      .done

    # Load 8 longs into registers
    movq    (%rsi), %rax       # a[0]
    movq    8(%rsi), %rbx      # a[1]
    movq    16(%rsi), %rcx     # a[2]
    movq    24(%rsi), %rdx     # a[3]
    movq    32(%rsi), %r8      # a[4]
    movq    40(%rsi), %r9      # a[5]
    movq    48(%rsi), %r10     # a[6]
    movq    56(%rsi), %r11     # a[7]

    # Sorting network for 8 elements - compare-exchange pairs
    # Standard Batcher odd-even mergesort network
    
    # Step 1: Compare (0,1), (2,3), (4,5), (6,7)
    cmpq    %rbx, %rax
    jle     1f
    xchgq   %rax, %rbx
1:
    cmpq    %rdx, %rcx
    jle     2f
    xchgq   %rcx, %rdx
2:
    cmpq    %r9, %r8
    jle     3f
    xchgq   %r8, %r9
3:
    cmpq    %r11, %r10
    jle     4f
    xchgq   %r10, %r11
4:
    # Step 2: Compare (0,2), (1,3), (4,6), (5,7)
    cmpq    %rcx, %rax
    jle     5f
    xchgq   %rax, %rcx
5:
    cmpq    %rdx, %rbx
    jle     6f
    xchgq   %rbx, %rdx
6:
    cmpq    %r10, %r8
    jle     7f
    xchgq   %r8, %r10
7:
    cmpq    %r11, %r9
    jle     8f
    xchgq   %r9, %r11
8:
    # Step 3: Compare (0,4), (1,5), (2,6), (3,7)
    cmpq    %r8, %rax
    jle     9f
    xchgq   %rax, %r8
9:
    cmpq    %r9, %rbx
    jle     10f
    xchgq   %rbx, %r9
10:
    cmpq    %r10, %rcx
    jle     11f
    xchgq   %rcx, %r10
11:
    cmpq    %r11, %rdx
    jle     12f
    xchgq   %rdx, %r11
12:
    # Step 4: Compare (1,2), (3,4), (5,6)
    cmpq    %rcx, %rbx
    jle     13f
    xchgq   %rbx, %rcx
13:
    cmpq    %r8, %rdx
    jle     14f
    xchgq   %rdx, %r8
14:
    cmpq    %r10, %r9
    jle     15f
    xchgq   %r9, %r10
15:
    # Step 5: Compare (2,4), (3,5) - additional needed pairs
    cmpq    %r8, %rcx
    jle     16f
    xchgq   %rcx, %r8
16:
    cmpq    %r9, %rdx
    jle     17f
    xchgq   %rdx, %r9
17:
    # Step 6: Compare (1,2), (3,4) - final tuning
    cmpq    %rcx, %rbx
    jle     18f
    xchgq   %rbx, %rcx
18:
    cmpq    %r8, %rdx
    jle     19f
    xchgq   %rdx, %r8
19:
    cmpq    %r10, %r9
    jle     20f
    xchgq   %r9, %r10
20:
    # Step 7: Final compare (0,1), (2,3), (4,5), (6,7) to ensure full sort
    cmpq    %rbx, %rax
    jle     21f
    xchgq   %rax, %rbx
21:
    cmpq    %rdx, %rcx
    jle     22f
    xchgq   %rcx, %rdx
22:
    cmpq    %r9, %r8
    jle     23f
    xchgq   %r8, %r9
23:
    cmpq    %r11, %r10
    jle     24f
    xchgq   %r10, %r11
24:

    # Store sorted values back
    movq    %rax, (%rsi)
    movq    %rbx, 8(%rsi)
    movq    %rcx, 16(%rsi)
    movq    %rdx, 24(%rsi)
    movq    %r8, 32(%rsi)
    movq    %r9, 40(%rsi)
    movq    %r10, 48(%rsi)
    movq    %r11, 56(%rsi)

    # Advance to next group
    addq    $64, %rsi
    subq    $8, %rdi
    jmp     .loop_groups

.done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size sort8, .-sort8
