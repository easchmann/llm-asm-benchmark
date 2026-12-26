    .text
    .globl sort8
    .type sort8, @function

# void sort8(long n, long *a)
# Sorts each group of 8 consecutive 64-bit integers in ascending order.
# Uses a sorting network for 8 elements.

sort8:
    # System V calling convention:
    #   rdi = n (number of elements, multiple of 8)
    #   rsi = pointer to array a
    
    # Save callee-saved registers we will use: rbx, r12, r13
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    
    movq    %rsi, %r8          # r8 = pointer to start of current group
    movq    %rdi, %r9          # r9 = n
    shrq    $3, %r9            # r9 = n/8 = number of groups

    # Loop over groups
.sort8_loop:
    # Load 8 64-bit integers into registers
    # rax  = elem 0
    # rcx  = elem 1
    # rdx  = elem 2
    # r10  = elem 3
    # r11  = elem 4
    # r12  = elem 5
    # r13  = elem 6
    # rbx  = elem 7
    
    movq    (%r8), %rax
    movq    8(%r8), %rcx
    movq    16(%r8), %rdx
    movq    24(%r8), %r10
    movq    32(%r8), %r11
    movq    40(%r8), %r12
    movq    48(%r8), %r13
    movq    56(%r8), %rbx
    
    # Sorting network for 8 elements (19 comparators):
    # Comparator (i, j): if i > j, swap them
    
    # Stage 1: (0,1), (2,3), (4,5), (6,7)
    # (0,1): rax, rcx
    cmpq    %rcx, %rax
    jle     1f
    xchgq   %rax, %rcx
1:
    # (2,3): rdx, r10
    cmpq    %r10, %rdx
    jle     2f
    xchgq   %rdx, %r10
2:
    # (4,5): r11, r12
    cmpq    %r12, %r11
    jle     3f
    xchgq   %r11, %r12
3:
    # (6,7): r13, rbx
    cmpq    %rbx, %r13
    jle     4f
    xchgq   %r13, %rbx
4:
    # Stage 2: (0,2), (1,3), (4,6), (5,7)
    # (0,2): rax, rdx
    cmpq    %rdx, %rax
    jle     5f
    xchgq   %rax, %rdx
5:
    # (1,3): rcx, r10
    cmpq    %r10, %rcx
    jle     6f
    xchgq   %rcx, %r10
6:
    # (4,6): r11, r13
    cmpq    %r13, %r11
    jle     7f
    xchgq   %r11, %r13
7:
    # (5,7): r12, rbx
    cmpq    %rbx, %r12
    jle     8f
    xchgq   %r12, %rbx
8:
    # Stage 3: (0,4), (1,5), (2,6), (3,7)
    # (0,4): rax, r11
    cmpq    %r11, %rax
    jle     9f
    xchgq   %rax, %r11
9:
    # (1,5): rcx, r12
    cmpq    %r12, %rcx
    jle     10f
    xchgq   %rcx, %r12
10:
    # (2,6): rdx, r13
    cmpq    %r13, %rdx
    jle     11f
    xchgq   %rdx, %r13
11:
    # (3,7): r10, rbx
    cmpq    %rbx, %r10
    jle     12f
    xchgq   %r10, %rbx
12:
    # Stage 4: (1,5), (2,6)
    # (1,5): rcx, r12
    cmpq    %r12, %rcx
    jle     13f
    xchgq   %rcx, %r12
13:
    # (2,6): rdx, r13
    cmpq    %r13, %rdx
    jle     14f
    xchgq   %rdx, %r13
14:
    # Stage 5: (1,3), (2,4), (5,7)
    # (1,3): rcx, r10
    cmpq    %r10, %rcx
    jle     15f
    xchgq   %rcx, %r10
15:
    # (2,4): rdx, r11
    cmpq    %r11, %rdx
    jle     16f
    xchgq   %rdx, %r11
16:
    # (5,7): r12, rbx
    cmpq    %rbx, %r12
    jle     17f
    xchgq   %r12, %rbx
17:
    # Stage 6: (2,3), (4,5)
    # (2,3): rdx, r10
    cmpq    %r10, %rdx
    jle     18f
    xchgq   %rdx, %r10
18:
    # (4,5): r11, r12
    cmpq    %r12, %r11
    jle     19f
    xchgq   %r11, %r12
19:
    # Stage 7: (2,4)
    # (2,4): rdx, r11
    cmpq    %r11, %rdx
    jle     20f
    xchgq   %rdx, %r11
20:
    
    # Store sorted values back to memory
    movq    %rax, (%r8)
    movq    %rcx, 8(%r8)
    movq    %rdx, 16(%r8)
    movq    %r10, 24(%r8)
    movq    %r11, 32(%r8)
    movq    %r12, 40(%r8)
    movq    %r13, 48(%r8)
    movq    %rbx, 56(%r8)
    
    # Advance to next group
    addq    $64, %r8
    decq    %r9
    jne     .sort8_loop
    
    # Restore callee-saved registers
    popq    %r13
    popq    %r12
    popq    %rbx
    
    ret
    
    .size sort8, .-sort8
