/* sort8: sort each group of 8 signed 64-bit integers in ascending order.
 *       void sort8(long n, long *a)
 *       n is a positive multiple of 8.
 *       Uses a sorting network with scalar compare-exchanges.
 */
    .text
    .globl sort8

sort8:
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdi, %rcx          /* number of elements */
    shrq  $3, %rcx            /* number of groups of 8 */
    testq %rcx, %rcx
    jz    .Lend               /* if n == 0, do nothing */

.Lloop:
    /* Load 8 values */
    movq   0(%rsi), %r8
    movq   8(%rsi), %r9
    movq  16(%rsi), %r10
    movq  24(%rsi), %r11
    movq  32(%rsi), %r12
    movq  40(%rsi), %r13
    movq  48(%rsi), %r14
    movq  56(%rsi), %r15

    /* Sorting network for 8 elements (19 compare-exchanges) */

    /* (0,1): r8 <= r9 */
    movq   %r8, %rax
    cmovlq %r9, %r8
    cmovlq %rax, %r9

    /* (2,3): r10 <= r11 */
    movq   %r10, %rax
    cmovlq %r11, %r10
    cmovlq %rax, %r11

    /* (4,5): r12 <= r13 */
    movq   %r12, %rax
    cmovlq %r13, %r12
    cmovlq %rax, %r13

    /* (6,7): r14 <= r15 */
    movq   %r14, %rax
    cmovlq %r15, %r14
    cmovlq %rax, %r15

    /* (0,2): r8 <= r10 */
    movq   %r8, %rax
    cmovlq %r10, %r8
    cmovlq %rax, %r10

    /* (1,3): r9 <= r11 */
    movq   %r9, %rax
    cmovlq %r11, %r9
    cmovlq %rax, %r11

    /* (4,6): r12 <= r14 */
    movq   %r12, %rax
    cmovlq %r14, %r12
    cmovlq %rax, %r14

    /* (5,7): r13 <= r15 */
    movq   %r13, %rax
    cmovlq %r15, %r13
    cmovlq %rax, %r15

    /* (1,2): r9 <= r10 */
    movq   %r9, %rax
    cmovlq %r10, %r9
    cmovlq %rax, %r10

    /* (5,6): r13 <= r14 */
    movq   %r13, %rax
    cmovlq %r14, %r13
    cmovlq %rax, %r14

    /* (0,4): r8 <= r12 */
    movq   %r8, %rax
    cmovlq %r12, %r8
    cmovlq %rax, %r12

    /* (3,7): r11 <= r15 */
    movq   %r11, %rax
    cmovlq %r15, %r11
    cmovlq %rax, %r15

    /* (1,5): r9 <= r13 */
    movq   %r9, %rax
    cmovlq %r13, %r9
    cmovlq %rax, %r13

    /* (2,6): r10 <= r14 */
    movq   %r10, %rax
    cmovlq %r14, %r10
    cmovlq %rax, %r14

    /* (1,4): r9 <= r12 */
    movq   %r9, %rax
    cmovlq %r12, %r9
    cmovlq %rax, %r12

    /* (3,6): r11 <= r14 */
    movq   %r11, %rax
    cmovlq %r14, %r11
    cmovlq %rax, %r14

    /* (2,4): r10 <= r12 */
    movq   %r10, %rax
    cmovlq %r12, %r10
    cmovlq %rax, %r12

    /* (3,5): r11 <= r13 */
    movq   %r11, %rax
    cmovlq %r13, %r11
    cmovlq %rax, %r13

    /* (3,4): r11 <= r12 */
    movq   %r11, %rax
    cmovlq %r12, %r11
    cmovlq %rax, %r12

    /* Store sorted group back */
    movq   %r8,   0(%rsi)
    movq   %r9,   8(%rsi)
    movq   %r10, 16(%rsi)
    movq   %r11, 24(%rsi)
    movq   %r12, 32(%rsi)
    movq   %r13, 40(%rsi)
    movq   %r14, 48(%rsi)
    movq   %r15, 56(%rsi)

    addq   $64, %rsi          /* next group */
    decq   %rcx
    jnz    .Lloop

.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret
