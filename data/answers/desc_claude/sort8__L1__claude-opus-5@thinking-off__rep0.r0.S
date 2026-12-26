    .text
    .globl  sort8
    .type   sort8, @function

/*
 * void sort8(long n, long *a)
 *
 * rdi = n (positive multiple of 8)
 * rsi = a
 *
 * Sorts each consecutive group of 8 longs in ascending order using an
 * optimal-depth 19-comparator sorting network, implemented branch-free
 * with cmov.
 *
 * Network (Batcher-style, 19 comparators, depth 6):
 *   layer 1: (0,1) (2,3) (4,5) (6,7)
 *   layer 2: (0,2) (1,3) (4,6) (5,7)
 *   layer 3: (1,2) (5,6) (0,4) (3,7)
 *   layer 4: (1,5) (2,6)
 *   layer 5: (1,4) (3,6)
 *   layer 6: (2,4) (3,5)
 *   layer 7: (3,4)
 */

/* registers holding the 8 values:
 *   v0=rax v1=rcx v2=rdx v3=r8 v4=r9 v5=r10 v6=r11 v7=rbx
 * scratch: r12 (min), r13 (max)
 */

/* CMPSWAP a,b : ensure a<=b */
.macro CMPSWAP ra, rb
    movq    \ra, %r12
    movq    \rb, %r13
    cmpq    \rb, \ra           /* compare ra with rb */
    cmovg   \rb, %r12          /* r12 = min */
    cmovg   \ra, %r13          /* r13 = max */
    movq    %r12, \ra
    movq    %r13, \rb
.endm

sort8:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    testq   %rdi, %rdi
    jle     .Ldone

    /* loop counter: number of groups = n/8 */
    shrq    $3, %rdi            /* rdi = number of groups */
    testq   %rdi, %rdi
    jz      .Ldone

.Lloop:
    movq    0(%rsi),  %rax      /* v0 */
    movq    8(%rsi),  %rcx      /* v1 */
    movq    16(%rsi), %rdx      /* v2 */
    movq    24(%rsi), %r8       /* v3 */
    movq    32(%rsi), %r9       /* v4 */
    movq    40(%rsi), %r10      /* v5 */
    movq    48(%rsi), %r11      /* v6 */
    movq    56(%rsi), %rbx      /* v7 */

    /* layer 1 */
    CMPSWAP %rax, %rcx          /* 0,1 */
    CMPSWAP %rdx, %r8           /* 2,3 */
    CMPSWAP %r9,  %r10          /* 4,5 */
    CMPSWAP %r11, %rbx          /* 6,7 */

    /* layer 2 */
    CMPSWAP %rax, %rdx          /* 0,2 */
    CMPSWAP %rcx, %r8           /* 1,3 */
    CMPSWAP %r9,  %r11          /* 4,6 */
    CMPSWAP %r10, %rbx          /* 5,7 */

    /* layer 3 */
    CMPSWAP %rcx, %rdx          /* 1,2 */
    CMPSWAP %r10, %r11          /* 5,6 */
    CMPSWAP %rax, %r9           /* 0,4 */
    CMPSWAP %r8,  %rbx          /* 3,7 */

    /* layer 4 */
    CMPSWAP %rcx, %r10          /* 1,5 */
    CMPSWAP %rdx, %r11          /* 2,6 */

    /* layer 5 */
    CMPSWAP %rcx, %r9           /* 1,4 */
    CMPSWAP %r8,  %r11          /* 3,6 */

    /* layer 6 */
    CMPSWAP %rdx, %r9           /* 2,4 */
    CMPSWAP %r8,  %r10          /* 3,5 */

    /* layer 7 */
    CMPSWAP %r8,  %r9           /* 3,4 */

    movq    %rax, 0(%rsi)
    movq    %rcx, 8(%rsi)
    movq    %rdx, 16(%rsi)
    movq    %r8,  24(%rsi)
    movq    %r9,  32(%rsi)
    movq    %r10, 40(%rsi)
    movq    %r11, 48(%rsi)
    movq    %rbx, 56(%rsi)

    addq    $64, %rsi
    decq    %rdi
    jnz     .Lloop

.Ldone:
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
