# sort8: sort 8-long blocks in place
# void sort8(long n, long *a)
# System V: rdi = n, rsi = a
# n is a positive multiple of 8
# Sort each group of 8 consecutive 64-bit integers.

    .globl sort8
    .type sort8, @function

sort8:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n, rsi = a
    # num_groups = n / 8
    movq    %rdi, %r12          # r12 = n
    shrq    $3, %r12            # r12 = n / 8 = number of groups

    testq   %r12, %r12
    je      .Lend_groups

    leaq    0(%rsi), %r13       # r13 = pointer to current group start
    # r12 = number of groups remaining

.Lgroup_loop:
    # Load 8 longs from r13
    movq    0(%r13),  %rax      # a[0]
    movq    8(%r13),  %rbx      # a[1]
    movq    16(%r13), %rcx      # a[2]
    movq    24(%r13), %rdx      # a[3]
    movq    32(%r13), %r8       # a[4]
    movq    40(%r13), %r9       # a[5]
    movq    48(%r13), %r10      # a[6]
    movq    56(%r13), %r11      # a[7]

    # Bitonic sort network for 8 elements (ascending):
    # The network consists of 5 stages of 4 comparators each.
    # Each comparator is: compare-exchange so that first <= second.

    # Stage 1: (0,1), (2,3), (4,5), (6,7)
    cmpq    %rbx, %rax
    jle     .Lc1_1
    xchgq   %rax, %rbx
.Lc1_1:
    cmpq    %rdx, %rcx
    jle     .Lc1_2
    xchgq   %rcx, %rdx
.Lc1_2:
    cmpq    %r9, %r8
    jle     .Lc1_3
    xchgq   %r8, %r9
.Lc1_3:
    cmpq    %r11, %r10
    jle     .Lc1_4
    xchgq   %r10, %r11
.Lc1_4:

    # Stage 2: (0,2), (1,3), (4,6), (5,7)
    cmpq    %rcx, %rax
    jle     .Lc2_1
    xchgq   %rax, %rcx
.Lc2_1:
    cmpq    %rdx, %rbx
    jle     .Lc2_2
    xchgq   %rbx, %rdx
.Lc2_2:
    cmpq    %r10, %r8
    jle     .Lc2_3
    xchgq   %r8, %r10
.Lc2_3:
    cmpq    %r11, %r9
    jle     .Lc2_4
    xchgq   %r9, %r11
.Lc2_4:

    # Stage 3: (0,4), (1,5), (2,6), (3,7)
    cmpq    %r8, %rax
    jle     .Lc3_1
    xchgq   %rax, %r8
.Lc3_1:
    cmpq    %r9, %rbx
    jle     .Lc3_2
    xchgq   %rbx, %r9
.Lc3_2:
    cmpq    %r10, %rcx
    jle     .Lc3_3
    xchgq   %rcx, %r10
.Lc3_3:
    cmpq    %r11, %rdx
    jle     .Lc3_4
    xchgq   %rdx, %r11
.Lc3_4:

    # Stage 4: (0,2), (1,3), (4,6), (5,7)
    cmpq    %rcx, %rax
    jle     .Lc4_1
    xchgq   %rax, %rcx
.Lc4_1:
    cmpq    %rdx, %rbx
    jle     .Lc4_2
    xchgq   %rbx, %rdx
.Lc4_2:
    cmpq    %r10, %r8
    jle     .Lc4_3
    xchgq   %r8, %r10
.Lc4_3:
    cmpq    %r11, %r9
    jle     .Lc4_4
    xchgq   %r9, %r11
.Lc4_4:

    # Stage 5: (0,1), (2,3), (4,5), (6,7)
    cmpq    %rbx, %rax
    jle     .Lc5_1
    xchgq   %rax, %rbx
.Lc5_1:
    cmpq    %rdx, %rcx
    jle     .Lc5_2
    xchgq   %rcx, %rdx
.Lc5_2:
    cmpq    %r9, %r8
    jle     .Lc5_3
    xchgq   %r8, %r9
.Lc5_3:
    cmpq    %r11, %r10
    jle     .Lc5_4
    xchgq   %r10, %r11
.Lc5_4:

    # Store back
    movq    %rax,  0(%r13)
    movq    %rbx,  8(%r13)
    movq    %rcx,  16(%r13)
    movq    %rdx,  24(%r13)
    movq    %r8,   32(%r13)
    movq    %r9,   40(%r13)
    movq    %r10,  48(%r13)
    movq    %r11,  56(%r13)

    addq    $64, %r13         # move to next group (8 * 8 = 64 bytes)
    decq    %r12
    jne     .Lgroup_loop

.Lend_groups:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size sort8, .-sort8
