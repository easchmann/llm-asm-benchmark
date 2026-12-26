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
    # n * 8 bytes = total size
    # Use: lea (rbp, r12, 64) -> but lea scale is 8, so r12*8 gives n, not n*8.
    # We want a + n*8 = a + r12 * 64.
    # leaq (%rbp, %r12, 8) gives a + r12*8 = a + n. That's wrong.
    # We need a + n*8 bytes. Since n = r12 * 8, n*8 = r12 * 64.
    # So we need a + r12*64.
    # leaq (%rbp, %r12, 8) is not enough.
    # We can do: leaq (%rbp, %r12, 8), %r14 ; then shlq $3, %r14? No, r14 is address.
    # Better: compute total_bytes = n * 8.
    # movq %rdi, %r14 ; shlq $3, %r14 ; addq %rbp, %r14
    # But we saved n in r12 already (as n/8). Let's recompute from original or use r12.
    # n = r12 * 8. Total bytes = n * 8 = r12 * 64.
    # So end = rbp + r12 * 64.
    # We can do:
    # leaq (%rbp, %r12, 64) is not valid (scale must be 1,2,4,8).
    # So: leaq (%rbp, %r12, 8), %r14 ; then we have a + n. But we need a + 8n.
    # Let's just use: 
    movq    %rdi, %r14       # r14 = n
    shlq    $3, %r14         # r14 = n * 8 (total bytes)
    addq    %rbp, %r14       # r14 = a + n * 8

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

    # Round 1: (0,1), (2,3), (4,5), (6,7)
    cmpq    %rax, %rcx
    jle     .Lc1
    xchgq   %rax, %rcx
.Lc1:
    cmpq    %rdx, %r8
    jle     .Lc2
    xchgq   %rdx, %r8
.Lc2:
    cmpq    %r9, %r10
    jle     .Lc3
    xchgq   %r9, %r10
.Lc3:
    cmpq    %r11, %rdi
    jle     .Lc4
    xchgq   %r11, %rdi
.Lc4:

    # Round 2: (0,2), (1,3), (4,6), (5,7)
    cmpq    %rax, %rdx
    jle     .Lc5
    xchgq   %rax, %rdx
.Lc5:
    cmpq    %rcx, %r8
    jle     .Lc6
    xchgq   %rcx, %r8
.Lc6:
    cmpq    %r9, %r11
    jle     .Lc7
    xchgq   %r9, %r11
.Lc7:
    cmpq    %r10, %rdi
    jle     .Lc8
    xchgq   %r10, %rdi
.Lc8:

    # Round 3: (0,4), (1,5), (2,6), (3,7)
    cmpq    %rax, %r9
    jle     .Lc9
    xchgq   %rax, %r9
.Lc9:
    cmpq    %rcx, %r10
    jle     .Lc10
    xchgq   %rcx, %r10
.Lc10:
    cmpq    %rdx, %r11
    jle     .Lc11
    xchgq   %rdx, %r11
.Lc11:
    cmpq    %r8, %rdi
    jle     .Lc12
    xchgq   %r8, %rdi
.Lc12:

    # Round 4: (1,2), (3,4)
    cmpq    %rcx, %rdx
    jle     .Lc13
    xchgq   %rcx, %rdx
.Lc13:
    cmpq    %r8, %r9
    jle     .Lc14
    xchgq   %r8, %r9
.Lc14:

    # Round 5: (1,4), (2,5)
    cmpq    %rcx, %r9
    jle     .Lc15
    xchgq   %rcx, %r9
.Lc15:
    cmpq    %rdx, %r10
    jle     .Lc16
    xchgq   %rdx, %r10
.Lc16:

    # Round 6: (2,4)
    cmpq    %rdx, %r9
    jle     .Lc17
    xchgq   %rdx, %r9
.Lc17:

    # Round 7: (0,2), (1,3)
    cmpq    %rax, %rdx
    jle     .Lc18
    xchgq   %rax, %rdx
.Lc18:
    cmpq    %rcx, %r8
    jle     .Lc19
    xchgq   %rcx, %r8
.Lc19:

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
