/* x86-64 implementation of sort8 using scalar registers and conditional moves */
/* System V AMD64 ABI, GNU assembler, AT&T syntax */

#include <linux/unistd.h>

.text
.globl sort8
.type sort8, @function
.align 16

sort8:
    /* Save callee-saved registers we will use */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* rdi = n (number of elements), rsi = a (pointer to array) */
    /* Use rcx as loop counter (blocks of 8) */
    movq    %rdi, %rcx        /* rcx = n */
    testq   %rcx, %rcx
    jz      .Ldone            /* if n == 0, return */

    /* Main loop: process 8 elements per iteration */
.Lloop:
    /* Load 8 elements from memory into registers:
     * 0:%r8, 1:%r9, 2:%r10, 3:%r11, 4:%r12, 5:%r13, 6:%r14, 7:%r15
     */
    movq    (%rsi), %r8
    movq    8(%rsi), %r9
    movq    16(%rsi), %r10
    movq    24(%rsi), %r11
    movq    32(%rsi), %r12
    movq    40(%rsi), %r13
    movq    48(%rsi), %r14
    movq    56(%rsi), %r15

    /* Sorting network: 19 compare-swap steps */
    /* Step 0: {0,1} */
    cmpq    %r9, %r8
    cmovg   %r8, %rbx
    cmovg   %r9, %r8
    cmovg   %rbx, %r9

    /* Step 1: {2,3} */
    cmpq    %r11, %r10
    cmovg   %r10, %rbx
    cmovg   %r11, %r10
    cmovg   %rbx, %r11

    /* Step 2: {4,5} */
    cmpq    %r13, %r12
    cmovg   %r12, %rbx
    cmovg   %r13, %r12
    cmovg   %rbx, %r13

    /* Step 3: {6,7} */
    cmpq    %r15, %r14
    cmovg   %r14, %rbx
    cmovg   %r15, %r14
    cmovg   %rbx, %r15

    /* Step 4: {0,2} */
    cmpq    %r10, %r8
    cmovg   %r8, %rbx
    cmovg   %r10, %r8
    cmovg   %rbx, %r10

    /* Step 5: {1,3} */
    cmpq    %r11, %r9
    cmovg   %r9, %rbx
    cmovg   %r11, %r9
    cmovg   %rbx, %r11

    /* Step 6: {4,6} */
    cmpq    %r14, %r12
    cmovg   %r12, %rbx
    cmovg   %r14, %r12
    cmovg   %rbx, %r14

    /* Step 7: {5,7} */
    cmpq    %r15, %r13
    cmovg   %r13, %rbx
    cmovg   %r15, %r13
    cmovg   %rbx, %r15

    /* Step 8: {1,2} */
    cmpq    %r10, %r9
    cmovg   %r9, %rbx
    cmovg   %r10, %r9
    cmovg   %rbx, %r10

    /* Step 9: {5,6} */
    cmpq    %r14, %r13
    cmovg   %r13, %rbx
    cmovg   %r14, %r13
    cmovg   %rbx, %r14

    /* Step 10: {0,4} */
    cmpq    %r12, %r8
    cmovg   %r8, %rbx
    cmovg   %r12, %r8
    cmovg   %rbx, %r12

    /* Step 11: {3,7} */
    cmpq    %r15, %r11
    cmovg   %r11, %rbx
    cmovg   %r15, %r11
    cmovg   %rbx, %r15

    /* Step 12: {1,5} */
    cmpq    %r13, %r9
    cmovg   %r9, %rbx
    cmovg   %r13, %r9
    cmovg   %rbx, %r13

    /* Step 13: {2,6} */
    cmpq    %r14, %r10
    cmovg   %r10, %rbx
    cmovg   %r14, %r10
    cmovg   %rbx, %r14

    /* Step 14: {1,4} */
    cmpq    %r12, %r9
    cmovg   %r9, %rbx
    cmovg   %r12, %r9
    cmovg   %rbx, %r12

    /* Step 15: {3,6} */
    cmpq    %r14, %r11
    cmovg   %r11, %rbx
    cmovg   %r14, %r11
    cmovg   %rbx, %r14

    /* Step 16: {2,4} */
    cmpq    %r12, %r10
    cmovg   %r10, %rbx
    cmovg   %r12, %r10
    cmovg   %rbx, %r12

    /* Step 17: {3,5} */
    cmpq    %r13, %r11
    cmovg   %r11, %rbx
    cmovg   %r13, %r11
    cmovg   %rbx, %r13

    /* Step 18: {3,4} */
    cmpq    %r12, %r11
    cmovg   %r11, %rbx
    cmovg   %r12, %r11
    cmovg   %rbx, %r12

    /* Store sorted 8 elements back to memory */
    movq    %r8, (%rsi)
    movq    %r9, 8(%rsi)
    movq    %r10, 16(%rsi)
    movq    %r11, 24(%rsi)
    movq    %r12, 32(%rsi)
    movq    %r13, 40(%rsi)
    movq    %r14, 48(%rsi)
    movq    %r15, 56(%rsi)

    /* Advance pointer and decrement counter */
    addq    $64, %rsi         /* 8 * 8 bytes = 64 */
    subq    $8, %rcx
    jnz     .Lloop

.Ldone:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size sort8, .-sort8
