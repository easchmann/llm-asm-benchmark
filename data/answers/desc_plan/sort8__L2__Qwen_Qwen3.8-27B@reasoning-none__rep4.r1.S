    .file   "sort8.S"
    .globl  sort8
    .type   sort8, @function

/*
 * void sort8(long n, long *a)
 *
 * Sorts each block of 8 consecutive 64-bit integers in the array.
 * n is a positive multiple of 8.
 *
 * Uses a scalar sorting network for 8 elements with 19 compare-exchanges.
 *
 * Sorting network (Knuth's):
 *   (0,1) (2,3) (4,5) (6,7)
 *   (0,2) (1,3) (4,6) (5,7)
 *   (1,2) (5,6)
 *   (0,4) (1,5) (2,6) (3,7)
 *   (1,4) (2,5) (3,6)
 *   (1,2) (3,4)
 *   (2,3)
 */

    .macro CEX r1, r2
    # Compare-exchange: ensure r1 <= r2
    cmpq    \r2, \r1
    jle     1f
    xchgq   \r1, \r2
1:
    .endm

sort8:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11

    movq    %rdi, %r12
    shrq    $3, %r12            # r12 = n/8
    testq   %r12, %r12
    jz      .done

    movq    %rsi, %rbx          # rbx = current block pointer

.loop:
    # Load 8 longs
    movq    (%rbx),   %r13      # e0
    movq    8(%rbx),  %r14      # e1
    movq    16(%rbx), %r15      # e2
    movq    24(%rbx), %rax      # e3
    movq    32(%rbx), %rcx      # e4
    movq    40(%rbx), %r8       # e5
    movq    48(%rbx), %r9       # e6
    movq    56(%rbx), %r11      # e7

    # Sorting network for 8 elements
    # e0=r13, e1=r14, e2=r15, e3=rax
    # e4=rcx,  e5=r8,  e6=r9,  e7=r11

    # Step 1: (0,1), (2,3), (4,5), (6,7)
    CEX     %r13, %r14          # (e0, e1)
    CEX     %r15, %rax          # (e2, e3)
    CEX     %rcx, %r8           # (e4, e5)
    CEX     %r9,  %r11          # (e6, e7)

    # Step 2: (0,2), (1,3), (4,6), (5,7)
    CEX     %r13, %r15          # (e0, e2)
    CEX     %r14, %rax          # (e1, e3)
    CEX     %rcx, %r9           # (e4, e6)
    CEX     %r8,  %r11          # (e5, e7)

    # Step 3: (1,2), (5,6)
    CEX     %r14, %r15          # (e1, e2)
    CEX     %r8,  %r9           # (e5, e6)

    # Step 4: (0,4), (1,5), (2,6), (3,7)
    CEX     %r13, %rcx          # (e0, e4)
    CEX     %r14, %r8           # (e1, e5)
    CEX     %r15, %r9           # (e2, e6)
    CEX     %rax, %r11          # (e3, e7)

    # Step 5: (1,4), (2,5), (3,6)
    CEX     %r14, %rcx          # (e1, e4)
    CEX     %r15, %r8           # (e2, e5)
    CEX     %rax, %r9           # (e3, e6)

    # Step 6: (1,2), (3,4)
    CEX     %r14, %r15          # (e1, e2)
    CEX     %rax, %rcx          # (e3, e4)

    # Step 7: (2,3)
    CEX     %r15, %rax          # (e2, e3)

    # Store results back
    movq    %r13, (%rbx)
    movq    %r14, 8(%rbx)
    movq    %r15, 16(%rbx)
    movq    %rax, 24(%rbx)
    movq    %rcx, 32(%rbx)
    movq    %r8,  40(%rbx)
    movq    %r9,  48(%rbx)
    movq    %r11, 56(%rbx)

    addq    $64, %rbx
    decq    %r12
    jnz     .loop

.done:
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   sort8, .-sort8
