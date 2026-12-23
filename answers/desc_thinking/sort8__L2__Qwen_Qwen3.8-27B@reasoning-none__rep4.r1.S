# sort8: sort 8-long blocks in place
# void sort8(long n, long *a)
# System V: rdi = n, rsi = a
# n is a positive multiple of 8
# Sort each group of 8 consecutive 64-bit integers.

    .globl sort8
    .type sort8, @function

    .macro cs a, b
        cmpq    \b, \a
        jle     1f
        xchgq   \a, \b
1:
    .endm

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

    # Bitonic sort network for 8 elements (20 comparators):
    # Stage 1: Sort adjacent pairs (ascending)
    cs      %rax, %rbx       # (0,1)
    cs      %rcx, %rdx       # (2,3)
    cs      %r8,  %r9        # (4,5)
    cs      %r10, %r11       # (6,7)

    # Stage 2: Sort quads (ascending)
    cs      %rax, %rcx       # (0,2)
    cs      %rbx, %rdx       # (1,3)
    cs      %r8,  %r10       # (4,6)
    cs      %r9,  %r11       # (5,7)

    # Stage 3: Merge the two sorted quads
    cs      %rax, %r8        # (0,4)
    cs      %rbx, %r9        # (1,5)
    cs      %rcx, %r10       # (2,6)
    cs      %rdx, %r11       # (3,7)

    # Stage 4: Sort sub-quads after merge
    cs      %rax, %rcx       # (0,2)
    cs      %rbx, %rdx       # (1,3)
    cs      %r8,  %r10       # (4,6)
    cs      %r9,  %r11       # (5,7)

    # Stage 5: Final sort of pairs
    cs      %rax, %rbx       # (0,1)
    cs      %rcx, %rdx       # (2,3)
    cs      %r8,  %r9        # (4,5)
    cs      %r10, %r11       # (6,7)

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
