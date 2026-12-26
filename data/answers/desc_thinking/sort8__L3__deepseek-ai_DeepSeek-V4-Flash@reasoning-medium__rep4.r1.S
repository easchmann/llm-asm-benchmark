/* sort8: sort each consecutive group of 8 signed 64-bit integers
 *        in ascending order in place.
 *        void sort8(long n, long *a)
 *        n is a positive multiple of 8.
 */
    .text
    .globl sort8

/* Macro for a compare-exchange: swap a and b if a > b.
 * Uses %rax as temporary; %rax is caller-saved.
 */
.macro cmpexch a, b
    cmpq    \b, \a
    movq    \a, %rax
    cmovgq  \b, \a
    cmovgq  %rax, \b
.endm

sort8:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rcx          /* n */
    shrq    $3, %rcx            /* number of 8-element groups */
    testq   %rcx, %rcx
    jz      .Lend

.Lloop:
    /* Load next group of 8 values into r8-r15 */
    movq    0(%rsi), %r8
    movq    8(%rsi), %r9
    movq    16(%rsi), %r10
    movq    24(%rsi), %r11
    movq    32(%rsi), %r12
    movq    40(%rsi), %r13
    movq    48(%rsi), %r14
    movq    56(%rsi), %r15

    /* Sorting network for 8 elements (19 compare-exchanges) */
    cmpexch %r8, %r9        /* 0,1 */
    cmpexch %r10, %r11      /* 2,3 */
    cmpexch %r12, %r13      /* 4,5 */
    cmpexch %r14, %r15      /* 6,7 */
    cmpexch %r8, %r10       /* 0,2 */
    cmpexch %r9, %r11       /* 1,3 */
    cmpexch %r12, %r14      /* 4,6 */
    cmpexch %r13, %r15      /* 5,7 */
    cmpexch %r9, %r10       /* 1,2 */
    cmpexch %r13, %r14      /* 5,6 */
    cmpexch %r8, %r12       /* 0,4 */
    cmpexch %r9, %r13       /* 1,5 */
    cmpexch %r10, %r14      /* 2,6 */
    cmpexch %r11, %r15      /* 3,7 */
    cmpexch %r10, %r12      /* 2,4 */
    cmpexch %r11, %r13      /* 3,5 */
    cmpexch %r9, %r12       /* 1,4 */
    cmpexch %r11, %r14      /* 3,6 */
    cmpexch %r10, %r11      /* 2,3 */

    /* Store sorted group back */
    movq    %r8,  0(%rsi)
    movq    %r9,  8(%rsi)
    movq    %r10, 16(%rsi)
    movq    %r11, 24(%rsi)
    movq    %r12, 32(%rsi)
    movq    %r13, 40(%rsi)
    movq    %r14, 48(%rsi)
    movq    %r15, 56(%rsi)

    addq    $64, %rsi           /* move to next group */
    decq    %rcx
    jnz     .Lloop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret
