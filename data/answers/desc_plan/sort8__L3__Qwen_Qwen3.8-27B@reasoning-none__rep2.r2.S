# void sort8(long n, long *a)
# Sort each consecutive group of 8 elements of a into ascending order.
# n is a positive multiple of 8.
# System V AMD64 ABI:
#   %rdi = n
#   %rsi = a

    .file   "sort8.S"
    .globl  sort8
    .type   sort8, @function

sort8:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # %rbp = base pointer a
    movq    %rsi, %rbp

    # %r12 = group count = n / 8
    movq    %rdi, %r12
    shrq    $3, %r12

    # If group count is 0, just return
    testq   %r12, %r12
    je      .Lsort8_exit

    # %r13 = current group base address (starts at a)
    movq    %rsi, %r13

    # %r14 = end address = a + n * 8
    movq    %rdi, %r14
    shlq    $3, %r14
    addq    %rbp, %r14

.Lsort8_loop:
    # Load 8 longs from %r13 into registers
    movq    (%r13),        %rax    # a0
    movq    8(%r13),       %rcx    # a1
    movq    16(%r13),      %rdx    # a2
    movq    24(%r13),      %r8     # a3
    movq    32(%r13),      %r9     # a4
    movq    40(%r13),      %r10    # a5
    movq    48(%r13),      %r11    # a6
    movq    56(%r13),      %rdi    # a7

    # Sorting network for 8 elements (19 comparators)
    # Comparator: ensure reg1 <= reg2 (swap if reg1 > reg2)
    # Using cmov for branchless swaps with a temporary

    # Round 1: (0,1), (2,3), (4,5), (6,7)
    # Comparator (rax, rcx)
    cmpq    %rax, %rcx
    jle     .Lno_swap_1
    xchgq   %rax, %rcx
.Lno_swap_1:
    # Comparator (rdx, r8)
    cmpq    %rdx, %r8
    jle     .Lno_swap_2
    xchgq   %rdx, %r8
.Lno_swap_2:
    # Comparator (r9, r10)
    cmpq    %r9, %r10
    jle     .Lno_swap_3
    xchgq   %r9, %r10
.Lno_swap_3:
    # Comparator (r11, rdi)
    cmpq    %r11, %rdi
    jle     .Lno_swap_4
    xchgq   %r11, %rdi
.Lno_swap_4:

    # Round 2: (0,2), (1,3), (4,6), (5,7)
    # Comparator (rax, rdx)
    cmpq    %rax, %rdx
    jle     .Lno_swap_5
    xchgq   %rax, %rdx
.Lno_swap_5:
    # Comparator (rcx, r8)
    cmpq    %rcx, %r8
    jle     .Lno_swap_6
    xchgq   %rcx, %r8
.Lno_swap_6:
    # Comparator (r9, r11)
    cmpq    %r9, %r11
    jle     .Lno_swap_7
    xchgq   %r9, %r11
.Lno_swap_7:
    # Comparator (r10, rdi)
    cmpq    %r10, %rdi
    jle     .Lno_swap_8
    xchgq   %r10, %rdi
.Lno_swap_8:

    # Round 3: (0,4), (1,5), (2,6), (3,7)
    # Comparator (rax, r9)
    cmpq    %rax, %r9
    jle     .Lno_swap_9
    xchgq   %rax, %r9
.Lno_swap_9:
    # Comparator (rcx, r10)
    cmpq    %rcx, %r10
    jle     .Lno_swap_10
    xchgq   %rcx, %r10
.Lno_swap_10:
    # Comparator (rdx, r11)
    cmpq    %rdx, %r11
    jle     .Lno_swap_11
    xchgq   %rdx, %r11
.Lno_swap_11:
    # Comparator (r8, rdi)
    cmpq    %r8, %rdi
    jle     .Lno_swap_12
    xchgq   %r8, %rdi
.Lno_swap_12:

    # Round 4: (1,2), (3,4)
    # Comparator (rcx, rdx)
    cmpq    %rcx, %rdx
    jle     .Lno_swap_13
    xchgq   %rcx, %rdx
.Lno_swap_13:
    # Comparator (r8, r9)
    cmpq    %r8, %r9
    jle     .Lno_swap_14
    xchgq   %r8, %r9
.Lno_swap_14:

    # Round 5: (1,4), (2,5)
    # Comparator (rcx, r9)
    cmpq    %rcx, %r9
    jle     .Lno_swap_15
    xchgq   %rcx, %r9
.Lno_swap_15:
    # Comparator (rdx, r10)
    cmpq    %rdx, %r10
    jle     .Lno_swap_16
    xchgq   %rdx, %r10
.Lno_swap_16:

    # Round 6: (2,4)
    # Comparator (rdx, r9)
    cmpq    %rdx, %r9
    jle     .Lno_swap_17
    xchgq   %rdx, %r9
.Lno_swap_17:

    # Round 7: (0,2), (1,3)
    # Comparator (rax, rdx)
    cmpq    %rax, %rdx
    jle     .Lno_swap_18
    xchgq   %rax, %rdx
.Lno_swap_18:
    # Comparator (rcx, r8)
    cmpq    %rcx, %r8
    jle     .Lno_swap_19
    xchgq   %rcx, %r8
.Lno_swap_19:

    # Store sorted values back to memory
    movq    %rax,     (%r13)
    movq    %rcx,     8(%r13)
    movq    %rdx,     16(%r13)
    movq    %r8,      24(%r13)
    movq    %r9,      32(%r13)
    movq    %r10,     40(%r13)
    movq    %r11,     48(%r13)
    movq    %rdi,     56(%r13)

    # Advance to next group
    addq    $64, %r13
    cmpq    %r14, %r13
    jl      .Lsort8_loop

.Lsort8_exit:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size   sort8, .-sort8
