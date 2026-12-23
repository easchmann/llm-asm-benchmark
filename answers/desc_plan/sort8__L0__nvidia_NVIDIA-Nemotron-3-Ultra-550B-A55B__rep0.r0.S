/*
 * sort8 - Sort an array of 64-bit integers in chunks of 8 using a fixed
 *         19-step sorting network.  The function sorts each chunk of 8
 *         elements in-place.
 *
 * System V AMD64 ABI:
 *   rdi = n (number of elements, multiple of 8)
 *   rsi = a (pointer to array of long)
 *
 * Callee-saved registers used: r12, r13, r14, r15
 */
.globl sort8
.type sort8,@function
sort8:
    /* Prologue: save callee-saved registers */
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* rcx = loop counter = n */
    movq    %rdi, %rcx
    testq   %rcx, %rcx
    jz      .Ldone                /* n == 0 (should not happen per spec) */

.Lloop:
    /* ---- Load 8 elements (64 bytes) from [rsi] ---- */
    movq    (%rsi),           %r8     /* element 0 */
    movq    8(%rsi),          %r9     /* element 1 */
    movq    16(%rsi),         %r10    /* element 2 */
    movq    24(%rsi),         %r11    /* element 3 */
    movq    32(%rsi),         %r12    /* element 4 */
    movq    40(%rsi),         %r13    /* element 5 */
    movq    48(%rsi),         %r14    /* element 6 */
    movq    56(%rsi),         %r15    /* element 7 */

    /* ---- Sorting network: 19 compare-swap steps ---- */
    /* Register mapping: 0->%r8, 1->%r9, 2->%r10, 3->%r11, 4->%r12, 5->%r13, 6->%r14, 7->%r15 */
    /* Macro-like expansion for each step: swap if reg_i > reg_j */

    /* Step 0: {0,1} */
    movq    %r8, %rax
    cmpq    %r9, %r8
    cmovg   %r9, %r8
    cmovg   %rax, %r9

    /* Step 1: {2,3} */
    movq    %r10, %rax
    cmpq    %r11, %r10
    cmovg   %r11, %r10
    cmovg   %rax, %r11

    /* Step 2: {4,5} */
    movq    %r12, %rax
    cmpq    %r13, %r12
    cmovg   %r13, %r12
    cmovg   %rax, %r13

    /* Step 3: {6,7} */
    movq    %r14, %rax
    cmpq    %r15, %r14
    cmovg   %r15, %r14
    cmovg   %rax, %r15

    /* Step 4: {0,2} */
    movq    %r8, %rax
    cmpq    %r10, %r8
    cmovg   %r10, %r8
    cmovg   %rax, %r10

    /* Step 5: {1,3} */
    movq    %r9, %rax
    cmpq    %r11, %r9
    cmovg   %r11, %r9
    cmovg   %rax, %r11

    /* Step 6: {4,6} */
    movq    %r12, %rax
    cmpq    %r14, %r12
    cmovg   %r14, %r12
    cmovg   %rax, %r14

    /* Step 7: {5,7} */
    movq    %r13, %rax
    cmpq    %r15, %r13
    cmovg   %r15, %r13
    cmovg   %rax, %r15

    /* Step 8: {1,2} */
    movq    %r9, %rax
    cmpq    %r10, %r9
    cmovg   %r10, %r9
    cmovg   %rax, %r10

    /* Step 9: {5,6} */
    movq    %r13, %rax
    cmpq    %r14, %r13
    cmovg   %r14, %r13
    cmovg   %rax, %r14

    /* Step 10: {0,4} */
    movq    %r8, %rax
    cmpq    %r12, %r8
    cmovg   %r12, %r8
    cmovg   %rax, %r12

    /* Step 11: {3,7} */
    movq    %r11, %rax
    cmpq    %r15, %r11
    cmovg   %r15, %r11
    cmovg   %rax, %r15

    /* Step 12: {1,5} */
    movq    %r9, %rax
    cmpq    %r13, %r9
    cmovg   %r13, %r9
    cmovg   %rax, %r13

    /* Step 13: {2,6} */
    movq    %r10, %rax
    cmpq    %r14, %r10
    cmovg   %r14, %r10
    cmovg   %rax, %r14

    /* Step 14: {1,4} */
    movq    %r9, %rax
    cmpq    %r12, %r9
    cmovg   %r12, %r9
    cmovg   %rax, %r12

    /* Step 15: {3,6} */
    movq    %r11, %rax
    cmpq    %r14, %r11
    cmovg   %r14, %r11
    cmovg   %rax, %r14

    /* Step 16: {2,4} */
    movq    %r10, %rax
    cmpq    %r12, %r10
    cmovg   %r12, %r10
    cmovg   %rax, %r12

    /* Step 17: {3,5} */
    movq    %r11, %rax
    cmpq    %r13, %r11
    cmovg   %r13, %r11
    cmovg   %rax, %r13

    /* Step 18: {3,4} */
    movq    %r11, %rax
    cmpq    %r12, %r11
    cmovg   %r12, %r11
    cmovg   %rax, %r12

    /* ---- Store sorted 8 elements back to [rsi] ---- */
    movq    %r8,  (%rsi)
    movq    %r9,  8(%rsi)
    movq    %r10, 16(%rsi)
    movq    %r11, 24(%rsi)
    movq    %r12, 32(%rsi)
    movq    %r13, 40(%rsi)
    movq    %r14, 48(%rsi)
    movq    %r15, 56(%rsi)

    /* ---- Advance to next chunk ---- */
    addq    $64, %rsi              /* 8 elements * 8 bytes = 64 bytes */
    subq    $8, %rcx
    jnz     .Lloop

.Ldone:
    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret
.size sort8, .-sort8
